# API Contract — AI-DP Prediction Service

Base URL (local dev): `http://localhost:8000` (Android emulator: `http://10.0.2.2:8000`).
All requests/responses are JSON. All routes except `/health`, `/conditions` and
`/auth/login` require `Authorization: Bearer <token>`.

Serving choice: **FastAPI** (not TFLite). The reference model per the blueprint is a
random-forest/ensemble; tree ensembles and SVMs do not convert to TensorFlow Lite
cleanly, and a small local API keeps the exact fitted scikit-learn pipeline
(preprocessing + model) as the single prediction path — guaranteeing the app's
predictions match the Python model bit-for-bit. Prediction latency is a few ms.

## Auth

`POST /auth/login` → `{ "username", "password" }`
```json
{ "token": "<bearer>", "user": {"id","username","full_name","role"} }
```
Seeded accounts: `admin`/`admin123` (administrator), `dr.moyo`/`practitioner123`
(practitioner).

## Form metadata

`GET /conditions` → per-condition field specs the app renders dynamically:
```json
{ "diabetes": { "key": "diabetes", "title": "Diabetes",
    "fields": [ {"name":"Glucose","label":"Glucose","kind":"numeric",
                 "min":40,"max":300,"unit":"mg/dL","options":null,"help":"..."} ] } }
```
`kind` is `numeric` or `categorical`; categorical fields carry `options` as
`{value: label}`.

## Prediction

`POST /predict`
```json
{ "condition": "heart", "patient_id": "<id|null>", "persist": true,
  "inputs": { "age": 66, "sex": 1, "cp": 3, ... } }
```
Response:
```json
{ "condition": "heart", "title": "Heart Disease",
  "probability": 0.966, "at_risk": true, "risk_level": "high",
  "threshold": 0.42, "model_name": "logistic_regression", "model_version": "1.0.0",
  "contributing_factors": [ {"feature":"ca","label":"Major vessels",
                             "value":"3","impact":0.21} ],
  "recommendation": "High heart disease risk. Prioritise a clinical review ...",
  "assessment_id": "<id if persisted>" }
```
- `risk_level` ∈ {`low`,`moderate`,`high`} — banded from `probability`.
- `at_risk` uses the model's tuned decision `threshold` (recall-optimised).
- `contributing_factors` are ranked by occlusion impact (how much each value raised risk).

### Input schema

| Condition | Fields |
|---|---|
| `diabetes` | Pregnancies, Glucose, BloodPressure, SkinThickness, Insulin, BMI, DiabetesPedigreeFunction, Age |
| `heart` | age, sex, cp, trestbps, chol, fbs, restecg, thalach, exang, oldpeak, slope, ca, thal |

Validation rejects out-of-range numerics (422) and unknown categorical values (422).

## Patients & history

- `GET /patients` — list.
- `POST /patients` → `{ "full_name", "reference?", "sex?", "date_of_birth?" }` → `{id, reference}`.
- `GET /patients/{id}/history` — patient record + chronological predictions (for trend charts).

## Admin (administrator role only)

- `GET /admin/users`, `POST /admin/users`, `POST /admin/users/{id}/deactivate`
- `GET /admin/logs?limit=` — audit trail (logins, predictions, account changes).

## Health

`GET /health` → status + loaded model names, versions and held-out metrics.
