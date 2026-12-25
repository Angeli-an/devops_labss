import os

import psycopg
from flask import Flask, jsonify, request, send_from_directory

DATABASE_URL = os.getenv("DATABASE_URL", "postgresql://lab:lab@localhost:5432/labdb")
FRONTEND = os.path.join(os.path.dirname(__file__), "..", "frontend")

app = Flask(__name__)
INSTANCE_ID = os.getenv("INSTANCE_ID", "backend")


@app.after_request
def add_instance(response):
    response.headers["X-Instance"] = INSTANCE_ID
    return response


def db():
    return psycopg.connect(DATABASE_URL)


def init_db():
    with db() as conn:
        conn.execute(
            "CREATE TABLE IF NOT EXISTS notes ("
            "id SERIAL PRIMARY KEY, text TEXT NOT NULL,"
            "created_at TIMESTAMPTZ DEFAULT now())"
        )


@app.get("/")
def index():
    return send_from_directory(FRONTEND, "index.html")


@app.get("/api/notes")
def list_notes():
    with db() as conn:
        rows = conn.execute("SELECT id, text FROM notes ORDER BY id DESC").fetchall()
    return jsonify([{"id": r[0], "text": r[1]} for r in rows])


@app.post("/api/notes")
def add_note():
    text = (request.get_json(silent=True) or {}).get("text", "").strip()
    if not text:
        return jsonify(error="empty text"), 400
    with db() as conn:
        conn.execute("INSERT INTO notes (text) VALUES (%s)", (text,))
    return jsonify(ok=True), 201


if __name__ == "__main__":
    init_db()
    app.run(host="127.0.0.1", port=int(os.getenv("PORT", "8000")))
