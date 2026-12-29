# Raspberry Pi 4 Nextcloud Homelab

![Raspberry Pi 4 / 5](https://img.shields.io/badge/Raspberry%20Pi%204%20%2F%205-A22846?style=for-the-badge&logo=raspberrypi&logoColor=white)
![Raspberry Pi OS Lite 64-bit](https://img.shields.io/badge/RPi%20OS%20Lite-64--bit-C51A4A?style=for-the-badge&logo=raspberrypi&logoColor=white)
![Nextcloud](https://img.shields.io/badge/Nextcloud-0082C9?style=for-the-badge&logo=nextcloud&logoColor=white)
![MariaDB 11](https://img.shields.io/badge/MariaDB%2011-003545?style=for-the-badge&logo=mariadb&logoColor=white)
![Redis 7](https://img.shields.io/badge/Redis%207-DC382D?style=for-the-badge&logo=redis&logoColor=white)
![Docker Compose](https://img.shields.io/badge/Docker%20Compose-2496ED?style=for-the-badge&logo=docker&logoColor=white)

Этот гайд — для тех, кто хочет поднять **собственное домашнее облачное хранилище** (аналог Google Диска или Яндекс Диска у себя дома, без подписок и сторонних серверов) на базе **Nextcloud**.

Инструкция написана так, чтобы её можно было просто повторить по пунктам: скопировать команды по порядку и получить рабочее облако в локальной сети с доступом с ПК и со смартфона. Все Docker-образы (`Nextcloud`, `MariaDB`, `Redis`) скачиваются с **официального Docker Hub** — в этом репозитории хранятся только готовые конфиги и вспомогательные скрипты.

---

## Что понадобится

- **Сервер:** **Raspberry Pi 4** или **Raspberry Pi 5** — рекомендуется версия **от 4 GB RAM** (на 2 GB тоже запустится, но под нагрузкой и при загрузке фото памяти будет впритык).
- **Накопитель:** **SSD от 256 GB** + **USB 3.0 → SATA / NVMe переходник** (или внешний корпус).
  - *Почему SSD, а не microSD:* база данных и кэш постоянно пишут на диск, обычные карты памяти быстро изнашиваются и тормозят. У SSD от 256 GB заметно выше ресурс перезаписи (TBW) и скорость.
  - В дальнейшем к Raspberry Pi можно дополнительно подключить один или несколько внешних **HDD** под архив фото, видео и резервные копии.
- **Операционная система:** рекомендуется **Raspberry Pi OS Lite (64-bit)** — версия без графического рабочего стола. Она почти не тратит ОЗУ и CPU на интерфейс, оставляя максимум ресурсов облаку (управление идёт по SSH). При желании можно использовать и обычную Raspberry Pi OS с рабочим столом, Ubuntu Server или любой другой Debian-based Linux — команды ниже подойдут и для них.
- **Сеть:** роутер и патч-корд (кабель Ethernet `eth0`).

> **Мой тестовый стенд, на котором проверен гайд:** Raspberry Pi 4 (4 GB RAM), системный SSD 480 GB, Raspberry Pi OS Lite (64-bit), проводное подключение `eth0` (Wi-Fi отключён).

---

## Пошаговая установка (Шаг 0 → Шаг 7)

Идите строго по шагам сверху вниз. Если какой-то шаг у вас уже выполнен — в начале пункта указано, когда его можно пропустить.

### Шаг 0. Установите ОС на SSD и подключите Raspberry Pi

> **Пропустите этот шаг и переходите к Шагу 1**, если ОС уже установлена и вы можете подключиться к Raspberry Pi по SSH.

#### 1. Запись ОС на SSD через Raspberry Pi Imager

1. Скачайте и установите на ПК официальную утилиту **[Raspberry Pi Imager](https://www.raspberrypi.com/software/)**.
2. Подключите ваш SSD к ПК через USB-переходник *(все данные на SSD будут стёрты)*.
3. В Raspberry Pi Imager выберите:
   - **Device:** `Raspberry Pi 4` (или `Raspberry Pi 5`).
   - **Operating System:** `Raspberry Pi OS (other)` → **Raspberry Pi OS Lite (64-bit)**.
   - **Storage:** ваш подключённый SSD.
4. Нажмите **Next** → **Edit Settings** (обязательно — в Lite-версии нет рабочего стола, поэтому доступ по SSH нужно включить заранее):
   - задайте **hostname** (например, `nextcloud-pi`);
   - задайте **логин и пароль** пользователя (по ним будем заходить по SSH);
   - настройте **часовой пояс** (Wi-Fi настраивать не нужно, если будете подключать по кабелю);
   - на вкладке **Services** включите **Enable SSH** (по паролю или по SSH-ключу).
5. Сохраните настройки, подтвердите запись и дождитесь окончания верификации. Безопасно извлеките SSD из ПК.

#### 2. Подключение самой Raspberry Pi

1. Выньте карту microSD из слота Raspberry Pi (если она там есть — иначе плата попытается загрузиться с карты, а не с SSD).
2. Подключите SSD через переходник в **синий порт USB 3.0** на Raspberry Pi *(чёрные порты — это USB 2.0, на них скорость диска будет сильно ниже)*.
3. Подключите кабель **Ethernet** от роутера в сетевой разъём платы.
4. Подключите **питание** (используйте нормальный БП: 5V / 3A для Pi 4 или 5V / 5A для Pi 5 — от слабой телефонной зарядки плата с SSD может нестабильно работать или перезагружаться).
5. Подождите ~1 минуту, пока система впервые загрузится, и посмотрите выданный IP-адрес Raspberry Pi в веб-интерфейсе вашего роутера (в списке подключённых клиентов).

> *(На современных Pi 4/5 загрузка с USB включена с завода. Если у вас старая ревизия Pi 4 и она не стартует с SSD, потребуется один раз обновить bootloader через microSD в том же Raspberry Pi Imager: `Misc utility images → Bootloader → USB Boot`.)*

---

### Шаг 1. Подключитесь по SSH и обновите систему

> **Можно пропустить**, если ОС уже обновлена и на ней стоят `git`, `curl` и `make`.

Подключитесь к Raspberry Pi со своего ПК:

```bash
ssh <ВАШ_ПОЛЬЗОВАТЕЛЬ>@<IP_ВАШЕЙ_PI>
```

Обновите пакеты и установите базовые утилиты (в образе **Raspberry Pi OS Lite** `git` и `make` часто не предустановлены):

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y git curl make htop
```

---

### Шаг 2. Настройте сеть (статический IP и отключение Wi-Fi)

> **Опционально**, если IP уже закреплён на роутере или вы подключаетесь по Wi-Fi.

1. В настройках вашего роутера (раздел **DHCP Reservation / Статические адреса**) закрепите постоянный локальный IP за Raspberry Pi — иначе после перезагрузки роутера адрес Nextcloud может измениться.
2. Если Raspberry Pi подключена по кабелю (`eth0`), отключите встроенный Wi-Fi (`wlan0`):

```bash
sudo nmcli radio wifi off
```

*(Чтобы Wi-Fi оставался выключенным и после перезагрузки, добавьте строку `dtoverlay=disable-wifi` в `/boot/firmware/config.txt`.)*

---

### Шаг 3. Установите Docker и Docker Compose

> **Пропустите этот шаг и переходите сразу к Шагу 4**, если Docker и Docker Compose уже установлены.

Установите Docker официальным скриптом и дайте вашему пользователю права запускать его без `sudo`:

```bash
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker "$USER"
```

Примените права группы (или просто выйдите и зайдите по SSH заново):

```bash
newgrp docker
```

Убедитесь, что всё установилось без ошибок:

```bash
docker --version && docker compose version
```

---

### Шаг 4. Подготовьте `docker-compose.yml` и `.env`

> Все образы (`nextcloud:stable-apache`, `mariadb:11`, `redis:7-alpine`) скачиваются напрямую с **официального Docker Hub**. Выберите удобный способ получить конфиги:

#### Вариант А (быстрый — клонировать этот репозиторий)

Сразу получите готовые `docker-compose.yml`, `.env.example`, `Makefile` и скрипт бэкапа `scripts/backup.sh`:

```bash
git clone https://github.com/hasthurik/raspberry-pi-nextcloud-homelab.git
cd raspberry-pi-nextcloud-homelab
cp .env.example .env
```

#### Вариант Б (без клонирования — создать файлы вручную)

<details>
<summary><b>Показать команды для ручного создания <code>docker-compose.yml</code> и <code>.env</code></b></summary>

```bash
mkdir -p ~/nextcloud && cd ~/nextcloud
```

Создайте `docker-compose.yml`:

```bash
cat <<'EOF' > docker-compose.yml
services:
  db:
    image: mariadb:11
    container_name: nextcloud-db
    restart: unless-stopped
    command: --transaction-isolation=READ-COMMITTED --binlog-format=ROW
    volumes:
      - ./db:/var/lib/mysql
    environment:
      - MARIADB_ROOT_PASSWORD=${MARIADB_ROOT_PASSWORD}
      - MARIADB_DATABASE=${MARIADB_DATABASE}
      - MARIADB_USER=${MARIADB_USER}
      - MARIADB_PASSWORD=${MARIADB_PASSWORD}
    healthcheck:
      test: ["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"]
      interval: 10s
      timeout: 5s
      retries: 10
      start_period: 30s
    networks:
      - nextcloud-net

  redis:
    image: redis:7-alpine
    container_name: nextcloud-redis
    restart: unless-stopped
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 5s
      retries: 5
    networks:
      - nextcloud-net

  app:
    image: nextcloud:stable-apache
    container_name: nextcloud-app
    restart: unless-stopped
    ports:
      - "${NEXTCLOUD_PORT:-8080}:80"
    depends_on:
      db:
        condition: service_healthy
      redis:
        condition: service_healthy
    volumes:
      - ./html:/var/www/html
      - ./data:/var/www/html/data
    environment:
      - MYSQL_HOST=db
      - MYSQL_DATABASE=${MARIADB_DATABASE}
      - MYSQL_USER=${MARIADB_USER}
      - MYSQL_PASSWORD=${MARIADB_PASSWORD}
      - REDIS_HOST=redis
      - NEXTCLOUD_TRUSTED_DOMAINS=${NEXTCLOUD_TRUSTED_DOMAINS}
      - PHP_MEMORY_LIMIT=${PHP_MEMORY_LIMIT:-512M}
      - PHP_UPLOAD_LIMIT=${PHP_UPLOAD_LIMIT:-2G}
    networks:
      - nextcloud-net

  cron:
    image: nextcloud:stable-apache
    container_name: nextcloud-cron
    restart: unless-stopped
    entrypoint: /cron.sh
    depends_on:
      db:
        condition: service_healthy
      redis:
        condition: service_healthy
    volumes:
      - ./html:/var/www/html
      - ./data:/var/www/html/data
    networks:
      - nextcloud-net

networks:
  nextcloud-net:
    driver: bridge
EOF
```

Создайте `.env`:

```bash
cat <<'EOF' > .env
MARIADB_ROOT_PASSWORD=CHANGE_ME_ROOT_PASS
MARIADB_DATABASE=nextcloud
MARIADB_USER=nextcloud
MARIADB_PASSWORD=CHANGE_ME_DB_PASS
NEXTCLOUD_PORT=8080
NEXTCLOUD_TRUSTED_DOMAINS=192.168.1.100 localhost
PHP_MEMORY_LIMIT=512M
PHP_UPLOAD_LIMIT=2G
EOF
```

</details>

#### Заполнение `.env`

Откройте `.env`:

```bash
nano .env
```

Отредактируйте **три обязательные строки** (остальные можно оставить как есть):

```env
MARIADB_ROOT_PASSWORD=придумайте_надёжный_пароль_1
MARIADB_PASSWORD=придумайте_надёжный_пароль_2
NEXTCLOUD_TRUSTED_DOMAINS=192.168.1.100 localhost
```

Где `192.168.1.100` — локальный IP вашей Raspberry Pi (его можно посмотреть командой `hostname -I`).

Сохраните файл в `nano`: `Ctrl + O` → `Enter` → `Ctrl + X`.

> [!NOTE]
> В `.env` уже заданы лимиты `PHP_MEMORY_LIMIT=512M` и `PHP_UPLOAD_LIMIT=2G`, чтобы без проблем загружать крупные видео со смартфона. При необходимости их можно увеличить.

---

### Шаг 5. Запустите хранилище

Запустите все контейнеры одной командой:

```bash
docker compose up -d
```

При первом запуске Docker скачает официальные образы с Docker Hub и автоматически дождётся готовности MariaDB и Redis (благодаря `healthcheck`), после чего запустит Nextcloud. Обычно это занимает 1–2 минуты.

Проверьте статус контейнеров:

```bash
docker compose ps
```

У всех 4 контейнеров (`nextcloud-db`, `nextcloud-redis`, `nextcloud-app`, `nextcloud-cron`) должен быть статус `Up`, а у `db` и `redis` — `(healthy)`.

---

### Шаг 6. Завершите настройку в браузере

1. Откройте на ПК браузер и перейдите по адресу `http://<IP_ВАШЕЙ_PI>:8080` (например, `http://192.168.1.100:8080`).
2. Придумайте **логин и пароль администратора** Nextcloud.
3. Раскройте раздел **«Хранилище и база данных»** и выберите вкладку **MySQL/MariaDB** — поля подключения уже заполнены из `.env`.
4. Нажмите **«Установить»** и подождите 1–2 минуты.
5. На экране выбора рекомендуемых приложений (Office, Talk, Mail и т.д.) нажмите **«Пропустить»**, чтобы не перегружать Raspberry Pi.
6. Откройте **Настройки администратора → Основные настройки → Фоновые задания** и убедитесь, что выбран пункт **Cron**.

---

### Шаг 7. Подключите смартфон

1. Установите официальное приложение **Nextcloud** ([Google Play](https://play.google.com/store/apps/details?id=com.nextcloud.client) / [App Store](https://apps.apple.com/app/nextcloud/id1125420102)).
2. Подключите телефон к домашнему Wi-Fi (в ту же локальную сеть, что и Raspberry Pi).
3. Укажите адрес сервера: `http://<IP_ВАШЕЙ_PI>:8080` и войдите под своей учётной записью.
4. При желании включите автозагрузку фото и видео в настройках приложения.

На этом установка завершена — вашим личным облаком уже можно пользоваться.

---

## Повседневное управление и обслуживание

### Быстрые команды (`Makefile`)

Если вы клонировали репозиторий (Вариант А), в папке проекта доступны короткие команды:

| Команда | Что делает |
| :--- | :--- |
| `make up` | Запустить все контейнеры |
| `make down` | Остановить контейнеры (файлы и БД сохраняются) |
| `make restart` | Перезапустить стек |
| `make ps` | Проверить статус и `healthcheck` |
| `make logs` | Смотреть логи в реальном времени |
| `make stats` | Потребление CPU и RAM контейнерами |
| `make update` | Обновить образы, перезапустить стек и удалить старые образы |
| `make backup` | Создать резервную копию БД и конфигурации |
| `make occ CMD="status"` | Выполнить команду `php occ` внутри Nextcloud |

### Мониторинг Raspberry Pi

```bash
htop                    # общая нагрузка CPU и ОЗУ
docker stats            # потребление ресурсов контейнерами
vcgencmd measure_temp   # температура процессора
vcgencmd get_throttled  # проверка троттлинга и питания (норма: 0x0)
```

В простое стек на Raspberry Pi 4 (4 GB RAM) потребляет примерно **~500–550 MB RAM (~14%)** и **1–2% CPU**.

### Резервное копирование и восстановление

Скрипт [scripts/backup.sh](./scripts/backup.sh) сам включает режим обслуживания, делает сжатый дамп базы данных (`db.sql.gz`), сохраняет `html/config`, удаляет бэкапы старше 7 дней и гарантированно выключает режим обслуживания после завершения.

```bash
# Бэкап БД и конфигурации в папку ./backups/
./scripts/backup.sh

# Бэкап на внешний диск вместе с файлами data/ и хранением 14 дней
BACKUP_DIR=/mnt/hdd/nextcloud-backups INCLUDE_DATA=true RETENTION_DAYS=14 ./scripts/backup.sh
```

Автоматический ночной бэкап через `crontab -e` (каждый день в 03:30):

```cron
30 3 * * * /home/<ВАШ_ПОЛЬЗОВАТЕЛЬ>/raspberry-pi-nextcloud-homelab/scripts/backup.sh >> /home/<ВАШ_ПОЛЬЗОВАТЕЛЬ>/nextcloud-backup.log 2>&1
```

<details>
<summary><b>Как восстановиться из бэкапа (Restore)</b></summary>

```bash
# 1. Включить режим обслуживания
docker exec -u www-data nextcloud-app php occ maintenance:mode --on

# 2. Восстановить базу данных
source .env
gunzip -c ./backups/<TIMESTAMP>/db.sql.gz | docker exec -i nextcloud-db mariadb -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" "$MARIADB_DATABASE"

# 3. При необходимости восстановить конфигурацию
tar -xzf ./backups/<TIMESTAMP>/config.tar.gz -C ./html

# 4. Пересканировать файлы (если восстанавливалась data/) и выключить режим обслуживания
docker exec -u www-data nextcloud-app php occ files:scan --all
docker exec -u www-data nextcloud-app php occ maintenance:mode --off
```

</details>

---

## Troubleshooting (Частые проблемы)

<details>
<summary><b>Ошибка <code>SQLSTATE[HY000] [1130] Host '...' is not allowed to connect to this MariaDB server</code></b></summary>

Возникает, если база данных инициализировалась с ошибкой или вы поменяли пароли в `.env` уже после первого запуска.

```bash
docker compose down
sudo rm -rf db
docker compose up -d
```

Также проверьте, что в веб-установщике выбрана вкладка **MySQL/MariaDB**, а не `PostgreSQL` или `SQLite`.

</details>

<details>
<summary><b>Ошибка <code>Access through untrusted domain</code></b></summary>

Появляется при открытии Nextcloud по новому IP-адресу или домену, которого не было в `.env` при установке:

```bash
docker exec -u www-data nextcloud-app php occ config:system:set trusted_domains 2 --value="192.168.1.100"
```

</details>

<details>
<summary><b>Nextcloud остался в режиме обслуживания (<code>Maintenance mode</code>)</b></summary>

Если во время бэкапа или обновления пропало питание, выключите режим вручную:

```bash
docker exec -u www-data nextcloud-app php occ maintenance:mode --off
```

</details>

---

## Справочно: архитектура и почему выбран такой стек

```mermaid
flowchart LR
    PC["ПК / Браузер"] --> Router["Роутер (LAN)"]
    Phone["Смартфон / Nextcloud App"] --> Router
    Router -->|HTTP :8080| App["nextcloud-app (Apache + PHP)"]

    subgraph Pi["Raspberry Pi (Docker Compose — nextcloud-net)"]
        App --> DB["nextcloud-db (MariaDB 11)"]
        App --> Redis["nextcloud-redis (Redis 7)"]
        Cron["nextcloud-cron (/cron.sh)"] --> DB
        Cron --> Redis
    end
```

- **Raspberry Pi OS Lite (64-bit):** без рабочего стола тратится минимум ОЗУ и CPU — почти вся память доступна контейнерам.
- **Системный SSD от 256 GB вместо microSD:** база данных и кэш активно пишут на диск, microSD в таком режиме быстро изнашиваются.
- **MariaDB 11 вместо SQLite:** уверенно держит одновременную загрузку фото с телефона и работу через браузер.
- **Redis 7 + отдельный `cron`:** ускоряют интерфейс и убирают фоновые тормоза.
- **Healthcheck в Docker Compose:** избавляет от ручных пауз (`sleep`) и ошибок при первом старте.

---

## Roadmap

- [x] Развёртывание Nextcloud + MariaDB на Raspberry Pi OS Lite (64-bit) и системном SSD
- [x] Доступ в локальной сети (ПК + мобильное приложение)
- [x] Redis-кэш, фоновый `cron`, `healthcheck`, `Makefile` и скрипт бэкапа с ротацией
- [ ] Удалённый доступ без статического IP (Tailscale или WireGuard)
- [ ] Подключение внешнего HDD и перенос папки `data/`
- [ ] HTTPS и локальный reverse proxy (Caddy / Nginx Proxy Manager)
- [ ] Замеры скорости копирования по LAN и скриншоты интерфейса
