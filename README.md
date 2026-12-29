# Raspberry Pi 4 Nextcloud Homelab

![Raspberry Pi 4](https://img.shields.io/badge/Raspberry%20Pi%204-A22846?style=for-the-badge&logo=raspberrypi&logoColor=white)
![Nextcloud](https://img.shields.io/badge/Nextcloud-0082C9?style=for-the-badge&logo=nextcloud&logoColor=white)
![MariaDB 11](https://img.shields.io/badge/MariaDB%2011-003545?style=for-the-badge&logo=mariadb&logoColor=white)
![Redis 7](https://img.shields.io/badge/Redis%207-DC382D?style=for-the-badge&logo=redis&logoColor=white)
![Docker Compose](https://img.shields.io/badge/Docker%20Compose-2496ED?style=for-the-badge&logo=docker&logoColor=white)

Пошаговое руководство и готовая Docker Compose конфигурация для развёртывания личного облачного хранилища **Nextcloud + MariaDB + Redis + Cron** на **Raspberry Pi 4**.

На текущем этапе настроена стабильная работа **внутри локальной сети** — доступ с ПК через браузер и со смартфона через официальное мобильное приложение. Удалённый доступ, HTTPS и подключение внешнего HDD вынесены в [Roadmap](#roadmap).

---

## Оглавление

- [Железо и окружение](#железо-и-окружение)
- [Архитектура](#архитектура)
- [Почему именно этот стек](#почему-именно-этот-стек)
- [Структура проекта](#структура-проекта)
- [Подготовка Raspberry Pi](#подготовка-raspberry-pi)
- [Развёртывание Nextcloud](#развёртывание-nextcloud)
- [Первичная настройка](#первичная-настройка)
- [Подключение смартфона](#подключение-смартфона)
- [Управление через Makefile](#управление-через-makefile)
- [Мониторинг нагрузки](#мониторинг-нагрузки)
- [Обслуживание: обновления, бэкапы и восстановление](#обслуживание-обновления-бэкапы-и-восстановление)
- [Troubleshooting (Решение проблем)](#troubleshooting-решение-проблем)
- [Roadmap](#roadmap)

---

## Железо и окружение

| Компонент | Конфигурация |
| :--- | :--- |
| **Сервер** | Raspberry Pi 4 (4 GB RAM) |
| **Накопитель** | Системный SSD 480 GB |
| **ОС** | Raspberry Pi OS (64-bit) |
| **Сеть** | Проводное подключение (`eth0`), Wi-Fi (`wlan0`) отключён |
| **Контейнеризация** | Docker + Docker Compose v2 |

---

## Архитектура

```mermaid
flowchart LR
    PC["ПК / Браузер"] --> Router["Роутер (LAN)"]
    Phone["Смартфон / Nextcloud App"] --> Router
    Router -->|HTTP :8080| App["nextcloud-app (Apache + PHP)"]

    subgraph Pi["Raspberry Pi 4 (Docker Compose — nextcloud-net)"]
        App --> DB["nextcloud-db (MariaDB 11)"]
        App --> Redis["nextcloud-redis (Redis 7)"]
        Cron["nextcloud-cron (/cron.sh)"] --> DB
        Cron --> Redis
    end
```

- **`nextcloud-app`** — основной веб-интерфейс и WebDAV/API, доступный на порту `8080` хоста (настраивается через `.env`).
- **`nextcloud-db`** — MariaDB 11 с `healthcheck`, доступная только внутри изолированной сети `nextcloud-net`.
- **`nextcloud-redis`** — Redis 7 для кэширования и блокировок файлов (transactional file locking).
- **`nextcloud-cron`** — отдельный контейнер для фоновых задач Nextcloud (`/cron.sh`), чтобы они не замедляли работу веб-интерфейса.

---

## Почему именно этот стек

| Решение | Зачем |
| :--- | :--- |
| **Системный SSD вместо microSD** | База данных и кэш активно пишут на диск — обычные microSD быстро деградируют и тормозят на случайной записи. |
| **MariaDB 11 вместо SQLite** | Встроенный SQLite плохо переносит одновременную загрузку фото с телефона и работу в браузере. |
| **Redis + отдельный `cron`** | Ускоряют отклик интерфейса на ARM-процессоре Raspberry Pi и убирают типовые предупреждения безопасности/производительности в админке Nextcloud. |
| **Healthcheck вместо `sleep 30`** | Контейнеры `app` и `cron` автоматически ждут полной готовности MariaDB и Redis перед стартом. |
| **Проводной Ethernet (`eth0`) без Wi-Fi** | Стабильная гигабитная скорость в локальной сети, меньше задержек и лишнего нагрева платы. |
| **Образ `nextcloud:stable-apache`** | Предсказуемые обновления в рамках стабильной ветки без риска случайного перехода на тестовые сборки. |

---

## Структура проекта

```text
raspberry-pi-nextcloud-homelab/
├── .env.example         # Шаблон переменных окружения и лимитов PHP
├── .gitattributes       # Фиксация LF-переносов строк для Linux-скриптов
├── .gitignore           # Исключение секретов, бэкапов и рабочих томов
├── LICENSE              # Лицензия MIT
├── Makefile             # Короткие команды управления стеком
├── docker-compose.yml   # Сервисы Nextcloud, MariaDB, Redis и Cron
├── scripts/
│   └── backup.sh        # Скрипт консистентного бэкапа с ротацией
└── README.md            # Документация и пошаговый гайд
```

---

## Подготовка Raspberry Pi

> Если на вашей Raspberry Pi уже установлены Docker и Docker Compose, переходите сразу к разделу [Развёртывание Nextcloud](#развёртывание-nextcloud).

### 1. Обновление системы

Подключитесь к Raspberry Pi по SSH и обновите пакеты:

```bash
sudo apt update && sudo apt upgrade -y
```

### 2. Статический локальный IP

Чтобы адрес Nextcloud не менялся после перезагрузки роутера, закрепите за MAC-адресом Raspberry Pi статический IP в настройках **DHCP Reservation** (DHCP-сервера) вашего роутера.

### 3. Отключение Wi-Fi (опционально, при работе по кабелю)

Если Raspberry Pi подключена по Ethernet (`eth0`), встроенный Wi-Fi (`wlan0`) можно отключить:

```bash
sudo nmcli radio wifi off
```

Чтобы отключить Wi-Fi на уровне загрузки системы, добавьте строку `dtoverlay=disable-wifi` в `/boot/firmware/config.txt` (или `/boot/config.txt` на старых версиях ОС) и перезагрузите устройство.

### 4. Установка Docker и Docker Compose

Установите Docker официальным скриптом и добавьте текущего пользователя в группу `docker`, чтобы запускать команды без `sudo`:

```bash
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker "$USER"
```

Перезайдите в SSH-сессию (или выполните `newgrp docker`) и проверьте установку:

```bash
docker --version
docker compose version
```

---

## Развёртывание Nextcloud

### 1. Клонирование репозитория и настройка `.env`

```bash
git clone https://github.com/hasthurik/raspberry-pi-nextcloud-homelab.git
cd raspberry-pi-nextcloud-homelab
cp .env.example .env
```

Откройте `.env` в редакторе:

```bash
nano .env
```

Задайте надёжные пароли, укажите локальный IP-адрес вашей Raspberry Pi в `NEXTCLOUD_TRUSTED_DOMAINS` и при необходимости скорректируйте лимиты PHP (по умолчанию `512M` памяти и `2G` на загрузку одного файла — удобно для видео со смартфона):

```env
MARIADB_ROOT_PASSWORD=ваш_надёжный_root_пароль
MARIADB_DATABASE=nextcloud
MARIADB_USER=nextcloud
MARIADB_PASSWORD=ваш_надёжный_пароль_бд

NEXTCLOUD_PORT=8080
NEXTCLOUD_TRUSTED_DOMAINS=192.168.1.100 localhost

PHP_MEMORY_LIMIT=512M
PHP_UPLOAD_LIMIT=2G
```

> [!IMPORTANT]
> Файл `.env` добавлен в `.gitignore` — никогда не публикуйте его в репозитории.

### 2. Запуск контейнеров

Благодаря встроенным `healthcheck` для MariaDB и Redis весь стек поднимается одной командой — Nextcloud сам дождётся готовности базы данных:

```bash
docker compose up -d
```

Проверьте, что все четыре контейнера запущены и `db` / `redis` в статусе `healthy`:

```bash
docker compose ps
```

---

## Первичная настройка

1. Откройте в браузере адрес `http://<IP_ВАШЕЙ_PI>:8080` (например, `http://192.168.1.100:8080`).
2. Придумайте логин и пароль администратора Nextcloud.
3. В разделе **«Хранилище и база данных»** выберите вкладку **MySQL/MariaDB** — параметры подключения подставятся автоматически из `.env`.
4. Нажмите **«Установить»** и дождитесь завершения инициализации.
5. На экране установки рекомендуемых приложений (Office, Talk, Mail, Calendar и т.д.) нажмите **«Пропустить»**, чтобы не перегружать Raspberry Pi 4 лишними фоновыми задачами. Нужные приложения можно доустановить позже.
6. В **Настройки администратора → Основные настройки → Фоновые задания** убедитесь, что выбран режим **Cron** (за него отвечает контейнер `nextcloud-cron`).

---

## Подключение смартфона

1. Установите официальное приложение **Nextcloud** ([Google Play](https://play.google.com/store/apps/details?id=com.nextcloud.client) / [App Store](https://apps.apple.com/app/nextcloud/id1125420102)).
2. Подключите смартфон к домашнему Wi-Fi (в ту же локальную сеть, что и Raspberry Pi).
3. Введите адрес сервера: `http://<IP_ВАШЕЙ_PI>:8080`.
4. Войдите под созданной учётной записью. При желании включите автозагрузку фото и видео в настройках приложения.

---

## Управление через Makefile

Для повседневной работы в проект добавлен `Makefile`:

| Команда | Описание |
| :--- | :--- |
| `make help` | Показать список всех доступных команд |
| `make up` | Запустить стек в фоне |
| `make down` | Остановить контейнеры (данные на диске сохраняются) |
| `make restart` | Перезапустить стек |
| `make ps` | Показать статус контейнеров и `healthcheck` |
| `make logs` | Смотреть логи в реальном времени |
| `make stats` | Показать потребление CPU и RAM контейнерами |
| `make update` | Скачать свежие образы, пересоздать контейнеры и очистить старые образы |
| `make backup` | Запустить скрипт резервного копирования `./scripts/backup.sh` |
| `make occ CMD="status"` | Выполнить произвольную команду `php occ` внутри контейнера |

---

## Мониторинг нагрузки

Проверять состояние Raspberry Pi и контейнеров можно встроенными утилитами:

```bash
# Общая нагрузка CPU и ОЗУ
htop

# Потребление ресурсов контейнерами
docker stats

# Температура процессора
vcgencmd measure_temp

# Проверка троттлинга и просадок питания (норма: throttled=0x0)
vcgencmd get_throttled
```

На базовом стеке в простое Raspberry Pi 4 (4 GB RAM) потребляет около **~500–550 MB RAM (~14%)** и **1–2% CPU**.

---

## Обслуживание: обновления, бэкапы и восстановление

### Обновление контейнеров

```bash
make update
# или вручную:
docker compose pull && docker compose up -d && docker image prune -f
```

### Резервное копирование

Скрипт [scripts/backup.sh](./scripts/backup.sh) автоматически включает режим обслуживания Nextcloud, делает сжатый дамп MariaDB (`db.sql.gz`), архивирует `html/config`, удаляет бэкапы старше 7 дней и **гарантированно** выключает режим обслуживания даже при ошибке (через `trap`).

```bash
# Сделать бэкап БД и конфигурации в ./backups/
chmod +x ./scripts/backup.sh
./scripts/backup.sh

# Бэкап на внешний диск вместе с пользовательскими файлами data/ и хранением 14 дней
BACKUP_DIR=/mnt/hdd/nextcloud-backups INCLUDE_DATA=true RETENTION_DAYS=14 ./scripts/backup.sh
```

Пример автоматического ночного бэкапа через `crontab -e` (каждый день в 03:30):

```cron
30 3 * * * /home/<USER>/raspberry-pi-nextcloud-homelab/scripts/backup.sh >> /home/<USER>/nextcloud-backup.log 2>&1
```

### Восстановление из бэкапа (Restore)

```bash
# 1. Включить режим обслуживания
docker exec -u www-data nextcloud-app php occ maintenance:mode --on

# 2. Восстановить базу данных из дампа
source .env
gunzip -c ./backups/<TIMESTAMP>/db.sql.gz | docker exec -i nextcloud-db mariadb -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" "$MARIADB_DATABASE"

# 3. При необходимости восстановить конфигурацию
tar -xzf ./backups/<TIMESTAMP>/config.tar.gz -C ./html

# 4. Пересканировать файлы (если восстанавливалась папка data/) и выключить режим обслуживания
docker exec -u www-data nextcloud-app php occ files:scan --all
docker exec -u www-data nextcloud-app php occ maintenance:mode --off
```

---

## Troubleshooting (Решение проблем)

### Ошибка `SQLSTATE[HY000] [1130] Host '...' is not allowed to connect to this MariaDB server`

Возникает, если база данных инициализировалась не до конца или в `.env` менялись пароли уже после первого запуска.

**Решение (для чистой переустановки БД):**

```bash
docker compose down
sudo rm -rf db
docker compose up -d
```

Проверьте логи MariaDB (`docker logs nextcloud-db | tail -n 20`) и убедитесь, что в веб-установщике Nextcloud выбрана вкладка **MySQL/MariaDB**, а не `PostgreSQL` или `SQLite`.

### Ошибка `Access through untrusted domain`

Появляется, если вы открываете Nextcloud по новому IP-адресу или домену, не указанному при установке.

**Решение:** добавьте адрес в доверенные домены через `occ`:

```bash
make occ CMD='config:system:set trusted_domains 2 --value="192.168.1.100"'
```

### Nextcloud «завис» в режиме обслуживания (`Maintenance mode`)

Если резервное копирование или обновление прервалось принудительно (например, отключилось питание), выключите режим вручную:

```bash
make occ CMD="maintenance:mode --off"
```

---

## Roadmap

- [x] Развёртывание Nextcloud + MariaDB в Docker на системном SSD
- [x] Проверка доступа в локальной сети (ПК + мобильное приложение)
- [x] Добавление Redis-кэша, фонового `cron`, `healthcheck` и скрипта бэкапа с ротацией
- [ ] Настройка удалённого доступа (Tailscale или WireGuard без покупки статического IP)
- [ ] Подключение внешнего HDD и перенос папки `data/`
- [ ] Настройка HTTPS и локального reverse proxy (Caddy / Nginx Proxy Manager)
- [ ] Замеры скорости копирования по LAN и добавление скриншотов в README
