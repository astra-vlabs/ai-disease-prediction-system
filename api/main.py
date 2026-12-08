"""FastAPI service — the application layer / single API gateway.

Owns authentication, role enforcement, input validation, assessment orchestration,
report generation, and audit logging. The Flutter app talks only to this service.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Optional

from fastapi import Depends, FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "ml"))
sys.path.insert(0, str(ROOT / "api"))

from config import CONDITIONS  # noqa: E402
import db  # noqa: E402
from auth import current_user, issue_token, require_admin  # noqa: E402
from predictor import Registry  # noqa: E402

app = FastAPI(title="AI-DP — Disease Prediction API", version="1.0.0")
app.add_middleware(
    CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"],
)

registry = Registry()


@app.on_event("startup")
def _startup() -> None:
    db.init_db(seed=True)
    registry.all()  # warm the models so first prediction is fast


# ----------------------------- schemas ------------------------------------
class LoginIn(BaseModel):
    username: str
    password: str


class PredictIn(BaseModel):
    condition: str
    inputs: dict
    patient_id: Optional[str] = None
    persist: bool = True


class PatientIn(BaseModel):
    full_name: str
    reference: Optional[str] = None
    sex: Optional[str] = None
    date_of_birth: Optional[str] = None
    # Optionally provision a patient login linked to this record.
    create_account: bool = False
    account_username: Optional[str] = None
    account_password: Optional[str] = None


class UserIn(BaseModel):
    username: str
    full_name: str
    role: str = Field(pattern="^(practitioner|administrator)$")
    password: str


class PatientRegisterIn(BaseModel):
    """Patient self-registration under a chosen practitioner."""
    full_name: str
    username: str
    password: str
    practitioner_id: str
    sex: Optional[str] = None
    date_of_birth: Optional[str] = None


# ----------------------------- helpers ------------------------------------
def validate_inputs(condition: str, inputs: dict) -> dict:
    cfg = CONDITIONS.get(condition)
    if not cfg:
        raise HTTPException(400, f"Unknown condition '{condition}'")
    clean = {}
    for f in cfg.fields:
        if f.name not in inputs or inputs[f.name] is None:
            raise HTTPException(422, f"Missing field '{f.name}'")
        try:
            val = float(inputs[f.name])
        except (TypeError, ValueError):
            raise HTTPException(422, f"Field '{f.name}' must be numeric")
        if f.kind == "numeric":
            if f.min is not None and val < f.min:
                raise HTTPException(422, f"'{f.name}' below minimum {f.min}")
            if f.max is not None and val > f.max:
                raise HTTPException(422, f"'{f.name}' above maximum {f.max}")
        elif f.kind == "categorical" and f.options is not None:
            if int(val) not in f.options:
                raise HTTPException(422, f"'{f.name}' must be one of {list(f.options)}")
            val = int(val)
        clean[f.name] = val
    return clean


# ----------------------------- routes -------------------------------------
@app.get("/health")
def health() -> dict:
    return {"status": "ok", "conditions": list(CONDITIONS),
            "models": {k: {"model": m.model_name, "version": m.version,
                           "metrics": m.metrics}
                       for k, m in registry.all().items()}}


@app.get("/conditions")
def conditions() -> dict:
    """Form metadata the app renders dynamically (fields, ranges, options)."""
    out = {}
    for key, cfg in CONDITIONS.items():
        out[key] = {
            "key": key, "title": cfg.title,
            "fields": [
                {"name": f.name, "label": f.label, "kind": f.kind,
                 "min": f.min, "max": f.max, "unit": f.unit,
                 "options": ({str(k): v for k, v in f.options.items()}
                             if f.options else None),
                 "help": f.help}
                for f in cfg.fields
            ],
        }
    return out


@app.post("/auth/login")
def login(body: LoginIn) -> dict:
    conn = db.connect()
    try:
        row = conn.execute(
            "SELECT * FROM users WHERE username = ? AND active = 1",
            (body.username,)).fetchone()
    finally:
        conn.close()
    if not row or not db.verify_password(body.password, row["password_hash"]):
        db.audit("login_failed", detail={"username": body.username})
        raise HTTPException(401, "Invalid username or password")
    user = dict(row)
    db.audit("login", user=user)
    return {"token": issue_token(user),
            "user": {"id": user["id"], "username": user["username"],
                     "full_name": user["full_name"], "role": user["role"]}}


@app.get("/me")
def me(user: dict = Depends(current_user)) -> dict:
    return user


def _patient_for_user(conn, user_id: str) -> dict | None:
    row = conn.execute(
        "SELECT * FROM patients WHERE account_user_id = ?", (user_id,)).fetchone()
    return dict(row) if row else None


@app.get("/practitioners")
def practitioners() -> list:
    """Public list of practitioners a patient can register under."""
    conn = db.connect()
    try:
        rows = conn.execute(
            "SELECT id, username, full_name FROM users"
            " WHERE role='practitioner' AND active=1 ORDER BY full_name").fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


@app.post("/auth/register_patient")
def register_patient(body: PatientRegisterIn) -> dict:
    conn = db.connect()
    try:
        if conn.execute("SELECT 1 FROM users WHERE username=?",
                        (body.username,)).fetchone():
            raise HTTPException(409, "Username already exists")
        prac = conn.execute(
            "SELECT id FROM users WHERE id=? AND role='practitioner' AND active=1",
            (body.practitioner_id,)).fetchone()
        if not prac:
            raise HTTPException(400, "Unknown practitioner")
        uid = db.new_id()
        conn.execute(
            "INSERT INTO users (id, username, full_name, role, password_hash, active,"
            " created_at) VALUES (?,?,?,?,?,1,?)",
            (uid, body.username, body.full_name, "patient",
             db.hash_password(body.password), db.now()))
        pid = db.new_id()
        ref = f"P-{pid[:6].upper()}"
        conn.execute(
            "INSERT INTO patients (id, reference, full_name, sex, date_of_birth,"
            " created_by, account_user_id, created_at) VALUES (?,?,?,?,?,?,?,?)",
            (pid, ref, body.full_name, body.sex, body.date_of_birth,
             body.practitioner_id, uid, db.now()))
        conn.commit()
        user = {"id": uid, "username": body.username,
                "full_name": body.full_name, "role": "patient"}
    finally:
        conn.close()
    db.audit("patient_register", user=user, detail={"practitioner": body.practitioner_id})
    return {"token": issue_token(user), "user": user, "patient_id": pid}


@app.post("/predict")
def predict(body: PredictIn, user: dict = Depends(current_user)) -> dict:
    clean = validate_inputs(body.condition, body.inputs)
    model = registry.get(body.condition)
    result = model.predict(clean)

    # Patients may only assess their own linked record.
    if user["role"] == "patient":
        conn = db.connect()
        try:
            mine = _patient_for_user(conn, user["id"])
        finally:
            conn.close()
        if not mine:
            raise HTTPException(403, "No patient record linked to this account")
        body.patient_id = mine["id"]
        body.persist = True

    if body.persist and body.patient_id:
        conn = db.connect()
        try:
            aid = db.new_id()
            conn.execute(
                "INSERT INTO assessments (id, patient_id, condition, inputs_json,"
                " status, created_by, created_at) VALUES (?,?,?,?,?,?,?)",
                (aid, body.patient_id, body.condition, json.dumps(clean),
                 "complete", user["id"], db.now()))
            conn.execute(
                "INSERT INTO predictions (id, assessment_id, condition, probability,"
                " risk_level, at_risk, model_name, model_version, result_json,"
                " created_at) VALUES (?,?,?,?,?,?,?,?,?,?)",
                (db.new_id(), aid, body.condition, result["probability"],
                 result["risk_level"], int(result["at_risk"]), result["model_name"],
                 result["model_version"], json.dumps(result), db.now()))
            conn.commit()
            result["assessment_id"] = aid
        finally:
            conn.close()
        db.audit("predict", user=user,
                 detail={"condition": body.condition, "patient_id": body.patient_id,
                         "risk_level": result["risk_level"]})
    return result


@app.get("/stats")
def stats(user: dict = Depends(current_user)) -> dict:
    """Dashboard summary: counts, risk distribution, recent activity."""
    conn = db.connect()
    try:
        patients = conn.execute("SELECT COUNT(*) n FROM patients").fetchone()["n"]
        total = conn.execute("SELECT COUNT(*) n FROM predictions").fetchone()["n"]
        high = conn.execute(
            "SELECT COUNT(*) n FROM predictions WHERE risk_level='high'").fetchone()["n"]
        by_level = {r["risk_level"]: r["n"] for r in conn.execute(
            "SELECT risk_level, COUNT(*) n FROM predictions GROUP BY risk_level")}
        recent = conn.execute(
            "SELECT p.condition, p.risk_level, p.probability, p.created_at,"
            " pt.full_name, pt.reference, pt.id AS patient_id"
            " FROM predictions p JOIN assessments a ON a.id = p.assessment_id"
            " JOIN patients pt ON pt.id = a.patient_id"
            " ORDER BY p.created_at DESC LIMIT 8").fetchall()
    finally:
        conn.close()
    return {
        "patients": patients, "assessments": total, "high_risk": high,
        "by_level": by_level,
        "recent": [dict(r) for r in recent],
        "models": {k: {"model": m.model_name,
                       "accuracy": m.metrics["accuracy"],
                       "recall": m.metrics["recall"]}
                   for k, m in registry.all().items()},
    }


@app.get("/patients")
def list_patients(user: dict = Depends(current_user)) -> list:
    conn = db.connect()
    try:
        rows = conn.execute(
            "SELECT * FROM patients ORDER BY created_at DESC").fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


@app.post("/patients")
def create_patient(body: PatientIn, user: dict = Depends(current_user)) -> dict:
    conn = db.connect()
    try:
        account_uid = None
        if body.create_account:
            if not body.account_username or not body.account_password:
                raise HTTPException(422, "Account username and password required")
            if conn.execute("SELECT 1 FROM users WHERE username=?",
                            (body.account_username,)).fetchone():
                raise HTTPException(409, "Account username already exists")
            account_uid = db.new_id()
            conn.execute(
                "INSERT INTO users (id, username, full_name, role, password_hash,"
                " active, created_at) VALUES (?,?,?,?,?,1,?)",
                (account_uid, body.account_username, body.full_name, "patient",
                 db.hash_password(body.account_password), db.now()))
        pid = db.new_id()
        ref = body.reference or f"P-{pid[:6].upper()}"
        conn.execute(
            "INSERT INTO patients (id, reference, full_name, sex, date_of_birth,"
            " created_by, account_user_id, created_at) VALUES (?,?,?,?,?,?,?,?)",
            (pid, ref, body.full_name, body.sex, body.date_of_birth,
             user["id"], account_uid, db.now()))
        conn.commit()
    finally:
        conn.close()
    db.audit("patient_create", user=user,
             detail={"reference": ref, "account": bool(account_uid)})
    return {"id": pid, "reference": ref, "account_created": bool(account_uid)}


@app.get("/me/patient")
def my_patient_record(user: dict = Depends(current_user)) -> dict:
    """The patient record + history for a logged-in patient account."""
    if user["role"] != "patient":
        raise HTTPException(403, "Patient account required")
    conn = db.connect()
    try:
        p = _patient_for_user(conn, user["id"])
        if not p:
            raise HTTPException(404, "No linked patient record")
        rows = conn.execute(
            "SELECT p.*, a.inputs_json FROM predictions p"
            " JOIN assessments a ON a.id = p.assessment_id"
            " WHERE a.patient_id = ? ORDER BY p.created_at ASC", (p["id"],)).fetchall()
        prac = conn.execute("SELECT full_name FROM users WHERE id=?",
                            (p["created_by"],)).fetchone()
    finally:
        conn.close()
    return {"patient": p,
            "practitioner": prac["full_name"] if prac else None,
            "history": [{**dict(r), "result": json.loads(r["result_json"])}
                        for r in rows]}


@app.get("/reports/inbox")
def reports_inbox(user: dict = Depends(current_user)) -> list:
    """Reports from patients this practitioner registered (report routing)."""
    if user["role"] not in ("practitioner", "administrator"):
        raise HTTPException(403, "Practitioner role required")
    conn = db.connect()
    try:
        where = "" if user["role"] == "administrator" else "WHERE pt.created_by = ?"
        params = () if user["role"] == "administrator" else (user["id"],)
        rows = conn.execute(
            "SELECT p.condition, p.risk_level, p.probability, p.created_at,"
            " p.result_json, pt.full_name, pt.reference, pt.id AS patient_id,"
            " pt.account_user_id"
            " FROM predictions p JOIN assessments a ON a.id = p.assessment_id"
            " JOIN patients pt ON pt.id = a.patient_id"
            f" {where} ORDER BY p.created_at DESC LIMIT 50", params).fetchall()
    finally:
        conn.close()
    return [{**dict(r), "self_reported": r["account_user_id"] is not None,
             "result": json.loads(r["result_json"])} for r in rows]


@app.get("/patients/{patient_id}/history")
def patient_history(patient_id: str, user: dict = Depends(current_user)) -> dict:
    conn = db.connect()
    try:
        patient = conn.execute("SELECT * FROM patients WHERE id = ?",
                               (patient_id,)).fetchone()
        if not patient:
            raise HTTPException(404, "Patient not found")
        rows = conn.execute(
            "SELECT p.*, a.inputs_json FROM predictions p"
            " JOIN assessments a ON a.id = p.assessment_id"
            " WHERE a.patient_id = ? ORDER BY p.created_at ASC", (patient_id,)).fetchall()
    finally:
        conn.close()
    return {"patient": dict(patient),
            "history": [{**dict(r), "result": json.loads(r["result_json"])} for r in rows]}


# ----------------------------- admin --------------------------------------
@app.get("/admin/users")
def admin_users(admin: dict = Depends(require_admin)) -> list:
    conn = db.connect()
    try:
        rows = conn.execute(
            "SELECT id, username, full_name, role, active, created_at FROM users"
            " ORDER BY created_at").fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


@app.post("/admin/users")
def admin_create_user(body: UserIn, admin: dict = Depends(require_admin)) -> dict:
    conn = db.connect()
    try:
        if conn.execute("SELECT 1 FROM users WHERE username = ?",
                        (body.username,)).fetchone():
            raise HTTPException(409, "Username already exists")
        uid = db.new_id()
        conn.execute(
            "INSERT INTO users (id, username, full_name, role, password_hash, active,"
            " created_at) VALUES (?,?,?,?,?,1,?)",
            (uid, body.username, body.full_name, body.role,
             db.hash_password(body.password), db.now()))
        conn.commit()
    finally:
        conn.close()
    db.audit("user_create", user=admin, detail={"username": body.username, "role": body.role})
    return {"id": uid}


@app.post("/admin/users/{user_id}/deactivate")
def admin_deactivate(user_id: str, admin: dict = Depends(require_admin)) -> dict:
    conn = db.connect()
    try:
        conn.execute("UPDATE users SET active = 0 WHERE id = ?", (user_id,))
        conn.commit()
    finally:
        conn.close()
    db.audit("user_deactivate", user=admin, detail={"user_id": user_id})
    return {"ok": True}


@app.get("/admin/logs")
def admin_logs(admin: dict = Depends(require_admin), limit: int = 100) -> list:
    conn = db.connect()
    try:
        rows = conn.execute(
            "SELECT * FROM audit_log ORDER BY created_at DESC LIMIT ?",
            (limit,)).fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()
