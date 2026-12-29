.PHONY: help up down restart ps logs stats update backup occ

help: ## Показать список доступных команд
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

up: ## Запустить все контейнеры в фоне
	docker compose up -d

down: ## Остановить и удалить контейнеры (данные сохраняются)
	docker compose down

restart: ## Перезапустить стек
	docker compose restart

ps: ## Показать статус контейнеров и healthcheck
	docker compose ps

logs: ## Смотреть логи контейнеров в реальном времени
	docker compose logs -f --tail=100

stats: ## Показать потребление CPU и RAM контейнерами
	docker stats --no-stream

update: ## Обновить образы и пересоздать контейнеры
	docker compose pull
	docker compose up -d
	docker image prune -f

backup: ## Создать резервную копию БД и конфигурации Nextcloud
	bash ./scripts/backup.sh

occ: ## Выполнить команду occ (пример: make occ CMD="status")
	docker exec -u www-data nextcloud-app php occ $(CMD)
