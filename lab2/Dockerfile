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
