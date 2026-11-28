#!/usr/bin/env bash
# =====================================================================
# deploy.sh — memperbarui website ICONNET di server (cPanel Terminal / VPS)
#
# Pemakaian (dari folder project di server):
#   bash deploy.sh               # ambil kode terbaru dari GitHub (git pull) lalu update
#   bash deploy.sh --tanpa-git   # kode sudah diunggah (mis. oleh GitHub Actions / upload manual)
#   bash deploy.sh --tanpa-backup   # lewati backup database (tidak disarankan)
#
# AMAN UNTUK DATA:
#   - hanya menjalankan "php artisan migrate --force" (migrasi BARU saja)
#   - TIDAK PERNAH menjalankan migrate:fresh / refresh / reset / db:wipe / db:seed
#   - sebelum migrasi, database MySQL dibackup ke storage/backups/ (jika mysqldump tersedia)
# =====================================================================
set -euo pipefail

cd "$(dirname "$0")"
PHP="${PHP_BIN:-php}"
PAKAI_GIT=1
BACKUP=1
for arg in "$@"; do
  case "$arg" in
    --tanpa-git) PAKAI_GIT=0 ;;
    --tanpa-backup) BACKUP=0 ;;
    *) echo "Opsi tidak dikenal: $arg"; exit 1 ;;
  esac
done

info() { printf '\n\033[1;36m==> %s\033[0m\n' "$1"; }
gagal() { printf '\n\033[1;31mGAGAL: %s\033[0m\n' "$1"; exit 1; }

[ -f artisan ] || gagal "Jalankan dari folder project Laravel (file artisan tidak ditemukan)."
[ -f .env ] || gagal "File .env belum ada. Salin dari .env.example lalu isi (lihat DEPLOY.md)."
grep -q '^APP_KEY=base64:' .env || gagal "APP_KEY di .env masih kosong. Jalankan: $PHP artisan key:generate"

# Ambil nilai dari .env (tanpa tanda kutip)
env_val() { grep -E "^$1=" .env | tail -1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"; }

# 1) Kode terbaru
if [ "$PAKAI_GIT" = 1 ]; then
  info "Mengambil kode terbaru dari GitHub"
  [ -d .git ] || gagal "Folder ini bukan hasil git clone. Pakai: bash deploy.sh --tanpa-git"
  git checkout -- public/css 2>/dev/null || true   # hasil build lokal tidak menghalangi git pull
  git pull --ff-only
fi

# 2) Dependensi PHP (tanpa paket development)
if [ "$PAKAI_GIT" = 0 ] && [ -f vendor/autoload.php ]; then
  info "Memakai folder vendor/ yang sudah diunggah"
elif command -v composer >/dev/null 2>&1; then
  info "Memasang dependensi PHP (composer install --no-dev)"
  composer install --no-dev --optimize-autoloader --no-interaction --prefer-dist
elif [ -f vendor/autoload.php ]; then
  info "Composer tidak ada di server, memakai folder vendor/ yang sudah diunggah"
else
  gagal "Folder vendor/ belum ada dan composer tidak tersedia. Unggah folder vendor/ atau pasang composer."
fi

# 3) Aset CSS/JS (public/css sudah ikut di repo; public/build dibuat di sini bila npm tersedia)
if [ "$PAKAI_GIT" = 0 ] && [ -f public/build/manifest.json ]; then
  info "Memakai aset CSS/JS yang sudah di-build"
elif command -v npm >/dev/null 2>&1; then
  info "Build aset frontend (npm ci && npm run build)"
  npm ci --no-audit --no-fund && npm run build
elif [ ! -f public/build/manifest.json ]; then
  echo "PERINGATAN: public/build belum ada dan npm tidak tersedia. Halaman panel lama (/staff, /admin) butuh folder ini."
  echo "            Build di komputer (npm run build) lalu unggah folder public/build."
fi

# 4) Backup database sebelum migrasi
if [ "$BACKUP" = 1 ] && [ "$(env_val DB_CONNECTION)" = "mysql" ]; then
  if command -v mysqldump >/dev/null 2>&1; then
    info "Backup database ke storage/backups/"
    mkdir -p storage/backups
    FILE="storage/backups/db-$(date +%Y%m%d-%H%M%S).sql"
    MYSQL_PWD="$(env_val DB_PASSWORD)" mysqldump --single-transaction --no-tablespaces \
      -h "$(env_val DB_HOST)" -P "$(env_val DB_PORT)" -u "$(env_val DB_USERNAME)" "$(env_val DB_DATABASE)" > "$FILE" \
      || { rm -f "$FILE"; gagal "Backup database gagal. Periksa pengaturan DB_ di .env (atau pakai --tanpa-backup)."; }
    gzip -f "$FILE"
    echo "Backup tersimpan: $FILE.gz"
    # simpan 10 backup terakhir saja
    ls -1t storage/backups/db-*.sql.gz 2>/dev/null | tail -n +11 | xargs -r rm -f
  else
    echo "PERINGATAN: mysqldump tidak tersedia, backup dilewati. Backup manual lewat phpMyAdmin sebelum update besar."
  fi
fi

# 5) Mode perawatan selama update
info "Mengaktifkan mode perawatan"
"$PHP" artisan down --retry=15 || true
trap '"$PHP" artisan up >/dev/null 2>&1 || true' EXIT

# 6) Migrasi database: hanya yang baru, data lama tidak disentuh
info "Menjalankan migrasi baru (php artisan migrate --force)"
"$PHP" artisan migrate --force

# 7) Link folder foto (storage) bila belum ada
if [ ! -e public/storage ]; then
  info "Membuat link public/storage"
  "$PHP" artisan storage:link || echo "PERINGATAN: storage:link gagal. Lihat DEPLOY.md bagian Shared hosting."
fi

# 8) Cache konfigurasi, route, dan view
info "Menyusun ulang cache"
"$PHP" artisan optimize:clear
"$PHP" artisan config:cache
"$PHP" artisan route:cache
"$PHP" artisan view:cache

# 9) Izin folder yang harus bisa ditulis
chmod -R ug+rwX storage bootstrap/cache 2>/dev/null || true

info "Selesai. Website aktif kembali."
