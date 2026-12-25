# Лаба 0

Flask (backend) + HTML/JS (frontend) + PostgreSQL (отдельный сервис).

## Запуск (macOS)

```bash
brew install postgresql@16
brew services start postgresql@16
PG="$(brew --prefix postgresql@16)/bin"
$PG/psql -d postgres -c "CREATE USER lab WITH PASSWORD 'lab';"
$PG/psql -d postgres -c "CREATE DATABASE labdb OWNER lab ENCODING 'UTF8' TEMPLATE template0;"

python3 -m venv .venv
source .venv/bin/activate
pip install -r backend/requirements.txt
python backend/app.py
```

Открыть http://127.0.0.1:8000
