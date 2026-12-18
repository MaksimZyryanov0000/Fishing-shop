"""Подключение к PostgreSQL."""
import os
from pathlib import Path

import psycopg
from psycopg.rows import dict_row

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_URL = "postgresql://postgres@localhost:5432/fishing_shop"


class DatabaseUnavailable(Exception):
    """Не удалось подключиться к PostgreSQL (не запущен, неверный пароль, нет базы)."""


def load_env_file():
    """Читает настройки из файла .env рядом с программой (если он есть)."""
    path = BASE_DIR / ".env"
    if not path.exists():
        return
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        os.environ.setdefault(key.strip(), value.strip().strip("\"'"))


load_env_file()
DATABASE_URL = os.environ.get("DATABASE_URL", DEFAULT_URL)


def connect():
    """Новое соединение.

    В блоке ``with connect() as conn`` при успехе выполняется COMMIT,
    при любой ошибке — ROLLBACK, поэтому отклонённая запись не сохраняется.
    """
    try:
        return psycopg.connect(DATABASE_URL, row_factory=dict_row, connect_timeout=5)
    except psycopg.Error as exc:
        raise DatabaseUnavailable(str(exc).strip()) from exc
