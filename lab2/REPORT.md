# Лаба 2. Docker

Матюшичева Ангелина Константиновна, ИСУ 466665

Репозиторий: https://github.com/Angeli-an/devops_labss (папка `lab2`)

## Что я делала

Упаковала «Мои заметки» из лабы 0 в Docker: собрала плохой и хороший образ, сравнила их и подняла фронт, бэкенд и базу через `docker compose`.

## Подготовка

Сначала терминал отвечал `docker: command not found`. Помогло добавить папку с программами Docker в `PATH`.

![Docker найден, версия выводится](screenshots/1-docker.png)
*Рис. 1. Docker найден, версия выводится*

## Плохой Dockerfile

```dockerfile
# Плохая практика 1: тег latest и полный (тяжёлый) образ
FROM python:latest
WORKDIR /app
# Плохая практика 2: копируем всё сразу, любая правка кода сбрасывает кеш
COPY . .
# Плохая практика 3: лишние пакеты и неочищенный кеш apt
RUN apt-get update && apt-get install -y vim curl
RUN pip install -r backend/requirements.txt
ENV HOST=0.0.0.0
EXPOSE 8000
# Плохая практика 4: пользователь не задан, всё работает от root
CMD python backend/app.py
```

Первая сборка шла 981,7 секунды: почти всё это время скачивался огромный `python:latest`.

![Первая сборка плохого образа](screenshots/2-build-bad.png)
*Рис. 2. Первая сборка плохого образа*

## Хороший Dockerfile

```dockerfile
# этап сборки: ставим зависимости в отдельное окружение
FROM python:3.12.16-slim-bookworm AS builder
# сначала только список зависимостей, чтобы этот слой брался из кеша
COPY backend/requirements.txt .
RUN python -m venv /venv && /venv/bin/pip install --no-cache-dir -r requirements.txt

# итоговый этап: только окружение и код
FROM python:3.12.16-slim-bookworm
RUN useradd --create-home --uid 10001 app
WORKDIR /app
COPY --from=builder /venv /venv
# код меняется чаще всего, поэтому копируется последним
COPY backend/app.py backend/app.py
USER app
ENV HOST=0.0.0.0
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=3s --retries=3 \
  CMD ["/venv/bin/python", "-c", "import urllib.request as u; u.urlopen('http://127.0.0.1:8000/api/notes')"]
CMD ["/venv/bin/python", "backend/app.py"]
```

`.dockerignore`:

```text
.git
.venv
**/__pycache__
screenshots
*.md
.env
.DS_Store
```

## Что было плохо и как исправлено

| Плохая практика | Чем мешает | Как исправлено |
|---|---|---|
| `python:latest`, полный образ | версия может поменяться сама, образ тяжёлый | `python:3.12.16-slim-bookworm` |
| `COPY . .` до установки зависимостей | любая правка кода сбрасывает кеш | сначала `requirements.txt`, код в конце |
| лишние `vim`, `curl`, кеш apt | образ растёт без пользы | ничего лишнего, `--no-cache-dir`, multi-stage |
| запуск от root | взлом приложения даёт root в контейнере | пользователь `app` |
| `CMD` строкой | сигналы остановки получает оболочка, а не приложение | `CMD` в виде JSON |

Ещё в хорошем образе есть `HEALTHCHECK`: Docker сам проверяет, отвечает ли `/api/notes`. `.dockerignore` действует на обе сборки.

## Размер

| Образ | Disk usage | Content size |
|---|---|---|
| `notes:bad` | 1,8 ГБ | 457 МБ |
| `notes:good` | 257 МБ | 55,5 МБ |

![Сборка хорошего образа и размеры](screenshots/3-sizes.png)
*Рис. 3. Сборка хорошего образа и размеры*

## Кеш

Добавила в `app.py` одну строку и пересобрала оба образа.

| Образ | Время пересборки (`real`) |
|---|---|
| `notes:bad` | 1 мин 21,4 с |
| `notes:good` | 4,4 с |

В плохом образе код копируется раньше зависимостей, поэтому после правки заново выполнились `apt-get` (56,4 с) и `pip install` (19 с). В хорошем всё до копирования `app.py` взялось из кеша (`CACHED`), заново выполнился только последний слой.

![Правка кода и пересборка](screenshots/4-cache.png)
*Рис. 4. Правка кода и пересборка*

![Время обеих сборок](screenshots/5-time.png)
*Рис. 5. Время обеих сборок*

## Docker Compose

```yaml
services:
  db:
    image: postgres:16.10-alpine
    environment:
      POSTGRES_USER: lab
      POSTGRES_PASSWORD: lab   # учебный пароль, только для локального запуска
      POSTGRES_DB: labdb
    volumes:
      - pgdata:/var/lib/postgresql/data
    networks: [back]
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -h 127.0.0.1 -U lab -d labdb"]
      interval: 5s
      timeout: 3s
      retries: 10

  backend:
    build: .
    image: notes:good
    environment:
      DATABASE_URL: postgresql://lab:lab@db:5432/labdb
    depends_on:
      db:
        condition: service_healthy
    networks: [front, back]

  frontend:
    image: nginx:1.28.0-alpine
    ports:
      - "8080:80"
    volumes:
      - ./frontend:/usr/share/nginx/html:ro
      - ./nginx.conf:/etc/nginx/conf.d/default.conf:ro
    depends_on:
      backend:
        condition: service_healthy
    networks: [front]

volumes:
  pgdata:

networks:
  front:
  back:
```

`nginx.conf` для фронта:

```nginx
server {
    listen 80;
    root /usr/share/nginx/html;

    location /api {
        proxy_pass http://backend:8000;
    }
}
```

Одна команда `docker compose up -d --build` подняла все три сервиса.

![Все контейнеры запущены](screenshots/6-compose.png)
*Рис. 6. Все контейнеры запущены*

![Сайт на localhost:8080](screenshots/7-site.png)
*Рис. 7. Сайт на localhost:8080*

## Проверки

### Пользователь

`whoami` вернул `app`, то есть не root.

![Обычный пользователь в контейнере](screenshots/8-whoami.png)
*Рис. 8. Обычный пользователь в контейнере*

### Данные в томе

Удалила контейнер базы (`docker compose rm -sf db`) и подняла заново. Данные лежат в именованном томе `pgdata`, а не внутри контейнера. После пересоздания я обновила страницу: все три заметки на месте.

![Контейнер базы удалён и создан заново](screenshots/9-volume.png)
*Рис. 9. Контейнер базы удалён и создан заново*

![Заметки после пересоздания базы](screenshots/10-persist.png)
*Рис. 10. Заметки после пересоздания базы*

### Изоляция сети

Фронт в сети `front`, база в сети `back`, бэкенд в обеих. Из фронта имя `db` даже не находится (`bad address`), а из бэкенда соединение проходит.

![Фронт не видит базу, бэкенд видит](screenshots/11-network.png)
*Рис. 11. Фронт не видит базу, бэкенд видит*
