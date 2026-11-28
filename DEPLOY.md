# Deploy ICONNET ke Hosting

Ada dua file deploy di project ini. Keduanya **tidak bentrok** dengan panduan `PANDUAN-INTEGRASI.md`: panduan itu hanya penjelasan, sedangkan file di bawah ini yang benar-benar menjalankan update.

| File | Fungsi |
|---|---|
| `deploy.sh` | Satu perintah di server untuk update website: ambil kode, backup database, migrasi **baru saja**, cache |
| `.github/workflows/deploy.yml` | Deploy otomatis dari GitHub ke server setiap ada perubahan di branch `main` (aktif setelah Secrets diisi) |

**Keamanan data:** keduanya hanya menjalankan `php artisan migrate --force`, yaitu migrasi yang belum pernah dijalankan. Perintah `migrate:fresh`, `refresh`, `reset`, `db:wipe`, dan `db:seed` **tidak pernah** dijalankan. File `.env`, foto unggahan (`storage/`), dan database di server tidak ditimpa. Sebelum migrasi, database dibackup otomatis ke `storage/backups/` (10 backup terakhir disimpan).

---

## Langkah 1 — Pemasangan pertama di server (sekali saja)

Butuh hosting dengan **PHP 8.2+**, **MySQL/MariaDB**, dan **akses SSH/Terminal** (cPanel → *Terminal*, atau VPS).

```bash
# 1. Ambil kode dari GitHub
cd ~
git clone https://github.com/ziziyaya/iconnect-profile.git iconnet
cd iconnet

# 2. Buat .env lalu isi (APP_URL, DB_..., MAIL_...) — contoh lengkap ada di PANDUAN-INTEGRASI.md bagian 4a
cp .env.example .env
nano .env
php artisan key:generate

# 3. Jalankan deploy pertama
bash deploy.sh
```

Database:
- **Sudah punya database berisi data** → cukup isi `.env` dengan database itu. `deploy.sh` hanya menambah kolom/tabel baru.
- **Database baru kosong** → setelah `bash deploy.sh`, sekali saja jalankan
  `php artisan db:seed --force` dan `php artisan db:seed --class=IconnetKontenSeeder --force`, lalu ganti password akun contoh.

Arahkan domain ke folder `iconnet/public` (cPanel → *Domains* → *Document Root*). Jika tidak bisa, ikuti **PANDUAN-INTEGRASI.md bagian 4c (Cara 2)**. Aktifkan **SSL/https** karena kamera presensi wajib https.

Jika `composer` atau `npm` tidak ada di hosting: build di komputer (`composer install --no-dev`, `npm run build`), unggah folder `vendor/` dan `public/build/`, lalu jalankan `bash deploy.sh --tanpa-git`.

## Langkah 2 — Update berikutnya

Pilih salah satu:

**A. Manual (paling sederhana):** masuk Terminal/SSH, lalu
```bash
cd ~/iconnet && bash deploy.sh
```

**B. Otomatis dari GitHub (GitHub Actions):** setiap perubahan yang digabung ke branch `main` langsung terkirim ke server.
1. Di komputer, buat kunci SSH khusus deploy:
   `ssh-keygen -t ed25519 -f iconnet_deploy -N ""`
2. Isi kunci **publik** (`iconnet_deploy.pub`) ke server:
   cPanel → *SSH Access* → *Manage SSH Keys* → *Import Key* → lalu **Authorize**;
   atau di VPS tambahkan ke `~/.ssh/authorized_keys`.
3. Di GitHub: repo → **Settings → Secrets and variables → Actions → New repository secret**, tambahkan:

| Nama secret | Isi |
|---|---|
| `DEPLOY_HOST` | alamat server, mis. `domainanda.com` |
| `DEPLOY_USER` | user SSH (user cPanel / user VPS) |
| `DEPLOY_KEY` | isi file **private key** `iconnet_deploy` (seluruh teks) |
| `DEPLOY_PATH` | folder project di server, mis. `/home/namauser/iconnet` |
| `DEPLOY_PORT` | (opsional) port SSH, default `22`; beberapa cPanel memakai port lain |

4. Coba: tab **Actions → Deploy → Run workflow**. Selama Secrets belum diisi, workflow hanya menampilkan catatan “deploy dilewati” dan tidak melakukan apa-apa.

Workflow ini membangun `vendor/` dan CSS/JS di GitHub, mengirim file lewat `rsync` (tanpa `.env` dan `storage/`), lalu menjalankan `bash deploy.sh --tanpa-git` di server.

## Opsi `deploy.sh`

| Perintah | Kapan dipakai |
|---|---|
| `bash deploy.sh` | Server hasil `git clone`: ambil kode terbaru dari GitHub lalu update |
| `bash deploy.sh --tanpa-git` | Kode sudah diunggah (GitHub Actions, FTP, atau File Manager) |
| `bash deploy.sh --tanpa-backup` | Melewati backup database (tidak disarankan) |

## Mengembalikan database dari backup

```bash
gunzip -c storage/backups/db-YYYYMMDD-HHMMSS.sql.gz | mysql -u USER -p NAMA_DATABASE
```
(atau phpMyAdmin → Import file `.sql` hasil `gunzip`).
