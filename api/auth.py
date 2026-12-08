"""Lightweight token auth + role enforcement (no heavy deps).

Tokens are HMAC-signed JSON with an expiry — stateless, verifiable, and good enough
for a single-facility pilot. Swap for full JWT/OAuth when integrating with an HIS.
"""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import time
from typing import Optional

from fastapi import Depends, Header, HTTPException

from db import connect

SECRET = os.environ.get("AIDP_SECRET", "aidp-dev-secret-change-me").encode()
TOKEN_TTL = 60 * 60 * 8  # 8 hours


def _b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def _unb64(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def issue_token(user: dict) -> str:
    payload = {"sub": user["id"], "username": user["username"],
               "role": user["role"], "exp": int(time.time()) + TOKEN_TTL}
    body = _b64(json.dumps(payload).encode())
    sig = _b64(hmac.new(SECRET, body.encode(), hashlib.sha256).digest())
    return f"{body}.{sig}"


def decode_token(token: str) -> dict:
    try:
        body, sig = token.split(".", 1)
    except ValueError:
        raise HTTPException(401, "Malformed token")
    expected = _b64(hmac.new(SECRET, body.encode(), hashlib.sha256).digest())
    if not hmac.compare_digest(sig, expected):
        raise HTTPException(401, "Invalid token signature")
    payload = json.loads(_unb64(body))
    if payload.get("exp", 0) < time.time():
        raise HTTPException(401, "Token expired")
    return payload


def current_user(authorization: Optional[str] = Header(None)) -> dict:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(401, "Missing bearer token")
    payload = decode_token(authorization.split(" ", 1)[1])
    conn = connect()
    try:
        row = conn.execute(
            "SELECT id, username, full_name, role, active FROM users WHERE id = ?",
            (payload["sub"],)).fetchone()
    finally:
        conn.close()
    if not row or not row["active"]:
        raise HTTPException(401, "User inactive or not found")
    return dict(row)


def require_admin(user: dict = Depends(current_user)) -> dict:
    if user["role"] != "administrator":
        raise HTTPException(403, "Administrator role required")
    return user
