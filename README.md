# AI-Based Disease Prediction System (AI-DP)

Clinical decision-support for early screening of **diabetes** and **heart disease** in
resource-constrained healthcare settings. The system has three parts that are wired together
end to end (no mocked predictions):

| Part | Path | Purpose |
|---|---|---|
| ML pipeline | `ml/` | Fetches data, trains and compares six models per condition, tunes for recall, exports versioned model bundles and an on-device JSON export. |
| API service | `api/` | FastAPI gateway: login + role-based access, input validation, predictions, patient records, report routing, audit log, SQLite storage. |
| Mobile/desktop app | `app/` | Flutter client that runs the trained model **on-device** and syncs with the API for accounts, patients and reports. |

A self-contained copy of the training pipeline, with no dependency on the API or app, lives in
`model-training/` (see `model-training/README.md`).

## Key features

- **Two screening models**: Pima Indians Diabetes and UCI Cleveland Heart Disease datasets
  (`data/README.md` documents schemas, balance and quality).
- **Recall-first model selection**: each condition compares logistic regression, random forest,
  SVM, neural network, gradient boosting and a stacking ensemble. The decision threshold is tuned
  so that recall is at least 0.85 before accuracy is considered.
- **Explainable output**: each prediction returns a probability, a low/moderate/high risk band,
  a recommendation and the contributing factors, ranked by occlusion impact.
- **On-device inference**: `ml/export_ondevice.py` exports the fitted pipelines to JSON
  (`app/assets/models/`), and `app/lib/services/ondevice_model.dart` evaluates them in Dart.
  `app/test/ondevice_parity_test.dart` checks parity against vectors produced by the Python pipeline.
- **Roles**: administrators manage accounts and view audit logs. Practitioners register patients
  and receive reports. Patients can self-register under a practitioner and self-screen.
- **App extras**: PDF risk-report export (`pdf`/`printing`), history charts (`fl_chart`), biometric
  login where available (`local_auth`), and an offline token cache (`shared_preferences`).

## Results (held-out 20 % test set)

| Condition | Selected model | Threshold | Accuracy | Recall |
|---|---|---|---|---|
| Heart disease | logistic_regression | 0.42 | **0.885** | **0.964** |
| Diabetes | random_forest | 0.29 | 0.701 | **0.852** |

`ml/train.py` writes the full comparison to `ml/MODEL_RESULTS.md`, and `ml/test_harness.py`
writes the gate/edge-case log to `ml/TUNING_LOG.md`.

## Technology stack

- **Python 3.11+** (tested on 3.13): scikit-learn, imbalanced-learn, pandas, numpy, joblib, FastAPI, Uvicorn, Pydantic
- **Flutter 3.29+ / Dart ≥ 3.11**: provider, http, fl_chart, google_fonts, pdf, printing, local_auth, shared_preferences
- **SQLite** for the API data store (`api/aidp.sqlite3`, created on first run)

## Project structure

```
ai-disease-prediction-system/
├── api/              FastAPI service (main.py, auth.py, db.py, predictor.py, API_CONTRACT.md)
├── app/              Flutter app (lib/{models,screens,services,state,theme,widgets}, RELEASE.md)
├── data/             diabetes.csv, heart.csv, SOURCES.json, dataset README
├── ml/               config, preprocessing, training, export, test harness, models/
├── model-training/   standalone training package (no API/app dependency)
├── docs/             system blueprint, user guide, system guide and defence slides (HTML/PDF)
├── release/          prebuilt Android APK (ai-dp-v6.apk)
├── DESIGN.md         design-token reference used by the Flutter theme
└── requirements.txt  Python dependencies for ml/ and api/
```

## 1. ML pipeline

```bash
pip install -r requirements.txt

python ml/fetch_data.py       # download datasets into data/ (falls back to synthetic data if offline)
python ml/inspect_data.py     # (re)write data/README.md
python ml/train.py            # compare 6 models per condition -> ml/MODEL_RESULTS.md
python ml/export_model.py     # versioned bundles -> ml/models/*.joblib
python ml/export_ondevice.py  # JSON export + parity vectors -> app/assets/models/
python ml/test_harness.py     # verify targets + edge cases (exit code 0 = pass)
```

Feature definitions and targets live in `ml/config.py`, the single source of truth shared by
training and the API.

## 2. API service

```bash
cd api
python -m uvicorn main:app --host 0.0.0.0 --port 8000
```

- Interactive docs: <http://localhost:8000/docs>. The full contract is in `api/API_CONTRACT.md`.
- Main routes: `/health`, `/conditions`, `/auth/login`, `/auth/register_patient`, `/predict`,
  `/patients`, `/patients/{id}/history`, `/reports/inbox`, `/stats`, `/admin/users`, `/admin/logs`.
- On first start the database is seeded with two demo accounts: `admin` / `admin123`
  (administrator) and `dr.moyo` / `practitioner123` (practitioner). **Change or remove them
  before any real deployment.**

End-to-end check (the API must be running): `python ml/verify_e2e.py` sends known high- and
low-risk patients through both the in-process model and the HTTP API and asserts that they agree.

## 3. Flutter app

```bash
cd app
flutter pub get
flutter test          # includes the on-device parity test
flutter run           # or: flutter run -d windows / -d chrome
```

The app chooses the API base URL automatically: `http://10.0.2.2:8000` on the Android emulator,
`http://localhost:8000` elsewhere. To override it:

```bash
flutter run --dart-define=API_BASE=http://<host>:8000
```

### Android release build

```bash
cd app
dart run flutter_launcher_icons   # regenerate launcher icons from assets/logo.png
flutter build apk --release       # -> build/app/outputs/flutter-apk/
```

Signing is configured through `app/android/key.properties` and `app/android/aidp-release.jks`.
Both are git-ignored. Back them up, because Android requires the same key for every future update.
See `app/RELEASE.md` for details.

## Disclaimer

This is a screening and decision-support prototype trained on public research datasets. It is not
a medical device and must not replace clinical diagnosis.
