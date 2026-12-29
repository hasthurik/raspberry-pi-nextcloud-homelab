# Raspberry Pi 4 Nextcloud Homelab

![Raspberry Pi 4](https://img.shields.io/badge/Raspberry%20Pi%204-A22846?style=for-the-badge&logo=raspberrypi&logoColor=white)
![Nextcloud](https://img.shields.io/badge/Nextcloud-0082C9?style=for-the-badge&logo=nextcloud&logoColor=white)
![MariaDB 11](https://img.shields.io/badge/MariaDB%2011-003545?style=for-the-badge&logo=mariadb&logoColor=white)
![Docker Compose](https://img.shields.io/badge/Docker%20Compose-2496ED?style=for-the-badge&logo=docker&logoColor=white)

Пошаговое руководство и готовая Docker Compose конфигурация для развёртывания личного облачного хранилища **Nextcloud + MariaDB** на **Raspberry Pi 4**.

На текущем этапе настроена стабильная работа **внутри локальной сети** — доступ с ПК через браузер и со смартфона через официальное мобильное приложение. Удалённый доступ и расширение хранилища вынесены в [Roadmap](#roadmap).

---

## Оглавление

- [Железо и окружение](#железо-и-окружение)
- [Архитектура](#архитектура)
- [Структура проекта](#структура-проекта)
- [Подготовка Raspberry Pi](#подготовка-raspberry-pi)
- [Развёртывание Nextcloud](#развёртывание-nextcloud)
- [Первичная настройка](#первичная-настройка)
- [Подключение смартфона](#подключение-смартфона)
- [Мониторинг нагрузки](#мониторинг-нагрузки)
- [Обслуживание: обновления и бэкапы](#обслуживание-обновления-и-бэкапы)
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

```text
[ ПК / Браузер ]       ──┐
                         ├──► [ Роутер (LAN) ] ──► [ Raspberry Pi 4 (Docker) ]
[ Телефон / Nextcloud ] ─┘                           ├── nextcloud-app (:8080 -> :80)
                                                     └── nextcloud-db  (MariaDB 11)
```

- **`nextcloud-app`** — веб-приложение Nextcloud, проброшенное на порт `8080` хоста (настраивается в `.env`).
- **`nextcloud-db`** — база данных MariaDB 11, доступная только внутри внутренней сети Docker Compose.
- Все пользовательские данные (`data/`), файлы веб-приложения (`html/`) и база данных (`db/`) хранятся в локальных директориях рядом с `docker-compose.yml` и исключены из Git.

---

## Структура проекта

```text
raspberry-pi-nextcloud-homelab/
├── .env.example         # Шаблон переменных окружения
├── .gitignore           # Исключение секретов и рабочих томов
├── LICENSE              # Лицензия MIT
├── docker-compose.yml   # Описание сервисов Nextcloud и MariaDB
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

Если Raspberry Pi подключена по Ethernet (`eth0`), встроенный Wi-Fi (`wlan0`) можно отключить для снижения энергопотребления и исключения лишних сетевых маршрутов:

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

Задайте надёжные пароли и укажите локальный IP-адрес вашей Raspberry Pi в `NEXTCLOUD_TRUSTED_DOMAINS`:

```env
MARIADB_ROOT_PASSWORD=ваш_надёжный_root_пароль
MARIADB_DATABASE=nextcloud
MARIADB_USER=nextcloud
MARIADB_PASSWORD=ваш_надёжный_пароль_бд

NEXTCLOUD_PORT=8080
NEXTCLOUD_TRUSTED_DOMAINS=192.168.1.100 localhost
```

> [!IMPORTANT]
> Файл `.env` добавлен в `.gitignore` — никогда не публикуйте его в репозитории.

### 2. Запуск контейнеров

> [!TIP]
> Сначала запустите только контейнер `db` и дайте MariaDB ~30 секунд на первичную инициализацию и создание пользователя. Это избавит от ошибок подключения при первом старте Nextcloud.

```bash
docker compose up -d db
sleep 30
docker compose up -d app
```

Проверьте, что оба контейнера успешно запущены:

```bash
docker ps
```

У `nextcloud-db` и `nextcloud-app` должен быть статус `Up`.

---

## Первичная настройка

1. Откройте в браузере адрес `http://<IP_ВАШЕЙ_PI>:8080` (например, `http://192.168.1.100:8080`).
2. Придумайте логин и пароль администратора Nextcloud.
3. В разделе **«Хранилище и база данных»** выберите вкладку **MySQL/MariaDB** — параметры подключения подставятся автоматически из переменных окружения `.env`.
4. Нажмите **«Установить»** и дождитесь завершения инициализации.
5. На экране установки рекомендуемых приложений (Office, Talk, Mail, Calendar и т.д.) нажмите **«Пропустить»**, чтобы не перегружать Raspberry Pi 4 лишними фоновыми задачами. Нужные приложения можно легко доустановить позже.

---

## Подключение смартфона

1. Установите официальное приложение **Nextcloud** ([Google Play](https://play.google.com/store/apps/details?id=com.nextcloud.client) / [App Store](https://apps.apple.com/app/nextcloud/id1125420102)).
2. Подключите смартфон к домашнему Wi-Fi (в ту же локальную сеть, что и Raspberry Pi).
3. Введите адрес сервера: `http://<IP_ВАШЕЙ_PI>:8080`.
4. Войдите под созданной учётной записью. При желании включите автозагрузку фото и видео в настройках приложения.

---

## Мониторинг нагрузки

Проверять состояние Raspberry Pi и контейнеров можно встроенными утилитами:

```bash
# Общая нагрузка CPU и ОЗУ
htop

# Потребление ресурсов контейнерами в реальном времени
docker stats

# Температура процессора
vcgencmd measure_temp

# Проверка троттлинга и просадок питания (норма: throttled=0x0)
vcgencmd get_throttled
```

На базовом стеке (**Nextcloud + MariaDB**) в простое Raspberry Pi 4 (4 GB RAM) потребляет около **~500 MB RAM (~13%)** и **1–2% CPU**.

---

## Обслуживание: обновления и бэкапы

### Обновление контейнеров

```bash
docker compose pull
docker compose up -d
```

После обновления при необходимости удалите неиспользуемые старые образы:

```bash
docker image prune -f
```

### Резервное копирование

Для консистентного бэкапа рекомендуется кратковременно включить режим обслуживания Nextcloud, сделать дамп базы данных и скопировать директории `data/` и `html/config/`:

```bash
# 1. Включить режим обслуживания
docker exec -u www-data nextcloud-app php occ maintenance:mode --on

# 2. Сделать дамп базы данных MariaDB
source .env
docker exec nextcloud-db mariadb-dump --single-transaction -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" "$MARIADB_DATABASE" > nextcloud-db-backup.sql

# 3. Скопировать конфигурацию и файлы (например, на внешний диск)
# rsync -Aavx ./data ./html/config ./nextcloud-db-backup.sql /mnt/backup/nextcloud/

# 4. Выключить режим обслуживания
docker exec -u www-data nextcloud-app php occ maintenance:mode --off
```

---

## Troubleshooting (Решение проблем)

### Ошибка `SQLSTATE[HY000] [1130] Host '...' is not allowed to connect to this MariaDB server`

Возникает, если контейнер `nextcloud-app` обратился к базе раньше, чем MariaDB завершила первичную инициализацию пользователя.

**Решение:**

```bash
docker compose down
sudo rm -rf db
docker compose up -d db
sleep 30

# Убедитесь, что в логах появилась строка "ready for connections"
docker logs nextcloud-db | tail -n 10

docker compose up -d app
```

Также проверьте, что в веб-установщике Nextcloud выбрана вкладка **MySQL/MariaDB**, а не `PostgreSQL` или `SQLite`.

### Ошибка `Access through untrusted domain`

Появляется, если вы открываете Nextcloud по новому IP-адресу или локальному домену, не указанному при установке.

**Решение:** добавьте новый адрес в доверенные домены через `occ`:

```bash
docker exec -u www-data nextcloud-app php occ config:system:set trusted_domains 2 --value="192.168.1.100"
```

---

## Roadmap

- [x] Развёртывание Nextcloud + MariaDB в Docker на системном SSD
- [x] Проверка доступа в локальной сети (ПК + мобильное приложение)
- [ ] Настройка удалённого доступа (VPN / Tailscale или WireGuard без покупки статического IP)
- [ ] Подключение внешнего HDD и перенос папки `data/`
- [ ] Настройка HTTPS и локального reverse proxy (Nginx / Caddy) для домашней сети
