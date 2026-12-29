#!/usr/bin/env bash
set -euo pipefail

# Каталог для хранения резервных копий (можно переопределить: BACKUP_DIR=/mnt/hdd/backups ./scripts/backup.sh)
BACKUP_DIR="${BACKUP_DIR:-./backups}"
# Сколько дней хранить старые бэкапы
RETENTION_DAYS="${RETENTION_DAYS:-7}"
# Копировать ли папку data/ (по умолчанию false, чтобы не дублировать гигабайты на системный SSD;
# включите INCLUDE_DATA=true при бэкапе на внешний диск)
INCLUDE_DATA="${INCLUDE_DATA:-false}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
TIMESTAMP="$(date +%Y-%m-%d_%H-%M-%S)"
TARGET_DIR="${BACKUP_DIR}/${TIMESTAMP}"

cd "${PROJECT_DIR}"

if [[ ! -f ".env" ]]; then
  echo "Ошибка: файл .env не найден в ${PROJECT_DIR}" >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source ".env"
set +a

mkdir -p "${TARGET_DIR}"

cleanup() {
  echo "[*] Выключаем режим обслуживания Nextcloud..."
  docker exec -u www-data nextcloud-app php occ maintenance:mode --off >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "[1/4] Включаем режим обслуживания Nextcloud..."
docker exec -u www-data nextcloud-app php occ maintenance:mode --on

echo "[2/4] Создаём дамп MariaDB (${MARIADB_DATABASE})..."
docker exec nextcloud-db mariadb-dump \
  --single-transaction \
  --quick \
  -u"${MARIADB_USER}" \
  -p"${MARIADB_PASSWORD}" \
  "${MARIADB_DATABASE}" | gzip > "${TARGET_DIR}/db.sql.gz"

echo "[3/4] Архивируем конфигурацию Nextcloud (html/config)..."
if [[ -d "./html/config" ]]; then
  tar -czf "${TARGET_DIR}/config.tar.gz" -C "./html" config
else
  echo "Предупреждение: директория ./html/config не найдена, пропускаем." >&2
fi

if [[ "${INCLUDE_DATA}" == "true" ]]; then
  echo "[3.5/4] Копируем пользовательские данные (data/)..."
  rsync -Aax "./data/" "${TARGET_DIR}/data/"
fi

echo "[4/4] Удаляем бэкапы старше ${RETENTION_DAYS} дней..."
find "${BACKUP_DIR}" -mindepth 1 -maxdepth 1 -type d -mtime +"${RETENTION_DAYS}" -exec rm -rf {} +

echo "[✓] Резервная копия сохранена в: ${TARGET_DIR}"
