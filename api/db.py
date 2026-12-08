"""SQLite data layer: users, patients, assessments, predictions, audit log.

A relational store keeps every prediction traceable back to the record and model
version that produced it (Section 7 of the blueprint). SQLite keeps the pilot
zero-cost and file-based; the schema ports cleanly to Postgres later.
"""
from __future__ import annotations

import hashlib
import hmac
import json
import os
import sqlite3
import uuid
from datetime import datetime, timezone
from pathlib import Path

DB_PATH = Path(os.environ.get("AIDP_DB", Path(__file__).resolve().parent / "aidp.sqlite3"))


def now() -> str:
    return datetime.now(timezone.utc).isoformat()


def new_id() -> str:
    return uuid.uuid4().hex


def hash_password(password: str, salt: str | None = None) -> str:
    salt = salt or uuid.uuid4().hex
    dk = hashlib.pbkdf2_hmac("sha256", password.encode(), salt.encode(), 120_000)
    return f"{salt}${dk.hex()}"


def verify_password(password: str, stored: str) -> bool:
    try:
        salt, _ = stored.split("$", 1)
    except ValueError:
        return False
    return hmac.compare_digest(hash_password(password, salt), stored)


def connect() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    username TEXT UNIQUE NOT NULL,
    full_name TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('practitioner','administrator','patient')),
    password_hash TEXT NOT NULL,
    active INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS patients (
    id TEXT PRIMARY KEY,
    reference TEXT UNIQUE NOT NULL,
    full_name TEXT NOT NULL,
    sex TEXT,
    date_of_birth TEXT,
    created_by TEXT REFERENCES users(id),         -- registering practitioner
    account_user_id TEXT REFERENCES users(id),    -- linked patient login (optional)
    created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS assessments (
    id TEXT PRIMARY KEY,
    patient_id TEXT NOT NULL REFERENCES patients(id),
    condition TEXT NOT NULL,
    inputs_json TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'complete',
    created_by TEXT REFERENCES users(id),
    created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS predictions (
    id TEXT PRIMARY KEY,
    assessment_id TEXT NOT NULL REFERENCES assessments(id),
    condition TEXT NOT NULL,
    probability REAL NOT NULL,
    risk_level TEXT NOT NULL,
    at_risk INTEGER NOT NULL,
    model_name TEXT NOT NULL,
    model_version TEXT NOT NULL,
    result_json TEXT NOT NULL,
    created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS audit_log (
    id TEXT PRIMARY KEY,
    user_id TEXT,
    username TEXT,
    action TEXT NOT NULL,
    detail TEXT,
    created_at TEXT NOT NULL
);
"""


def init_db(seed: bool = True) -> None:
    conn = connect()
    try:
        conn.executescript(SCHEMA)
        conn.commit()
        if seed:
            _seed(conn)
    finally:
        conn.close()


def _seed(conn: sqlite3.Connection) -> None:
    existing = conn.execute("SELECT COUNT(*) AS n FROM users").fetchone()["n"]
    if existing:
        return
    seeds = [
        ("admin", "System Administrator", "administrator", "admin123"),
        ("dr.moyo", "Dr. T. Moyo", "practitioner", "practitioner123"),
    ]
    for username, full_name, role, pw in seeds:
        conn.execute(
            "INSERT INTO users (id, username, full_name, role, password_hash, active, created_at)"
            " VALUES (?,?,?,?,?,1,?)",
            (new_id(), username, full_name, role, hash_password(pw), now()),
        )
    conn.commit()


def audit(action: str, user: dict | None = None, detail: str | dict | None = None) -> None:
    if isinstance(detail, (dict, list)):
        detail = json.dumps(detail)
    conn = connect()
    try:
        conn.execute(
            "INSERT INTO audit_log (id, user_id, username, action, detail, created_at)"
            " VALUES (?,?,?,?,?,?)",
            (new_id(), (user or {}).get("id"), (user or {}).get("username"),
             action, detail, now()),
        )
        conn.commit()
    finally:
        conn.close()


if __name__ == "__main__":
    init_db()
    print(f"Initialised DB at {DB_PATH}")
