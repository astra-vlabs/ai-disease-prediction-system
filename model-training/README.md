# AI-DP — Model Training

Self-contained **training package** for the two pilot conditions, **diabetes** and
**heart disease**. It sources data, trains and compares models, tunes for recall,
gates the result, and exports artefacts.

It has **no dependency on the `api/` service or the Flutter app**. Nothing here
imports, calls, or requires them. The artefacts it produces are consumable by any
downstream system — a REST service, a mobile app, a notebook, or another language
entirely.

```
model-training/
├── data/          datasets + schema documentation
├── ml/            pipeline: config, preprocessing, training, export, gates
│   └── models/    versioned joblib bundles (fitted pipeline + threshold + metrics)
├── dist/ondevice/ framework-free JSON export (created by ml/export_ondevice.py)
├── use_model.py   standalone consumer example — scores patients with no api/
└── requirements.txt
```

## Install

```bash
pip install -r requirements.txt
```

Training-only dependencies — deliberately no `fastapi`/`uvicorn`. Python 3.11+
(tested on 3.13).

## Pipeline

Run from inside `ml/` (scripts resolve paths relative to the package root):

```bash
cd ml
python fetch_data.py        # download datasets -> ../data (synthetic fallback if offline)
python inspect_data.py      # schema, class balance, missing values -> ../data/README.md
python train.py             # compare 6 models per condition -> MODEL_RESULTS.md
python export_model.py      # versioned joblib bundles -> models/
python test_harness.py      # quality gates (exit 0 = pass) -> TUNING_LOG.md
python export_ondevice.py   # framework-free JSON -> ../dist/ondevice/
```

Retraining flow: edit `ml/config.py` (the **feature source of truth**) or model
hyperparameters → `train.py` → `export_model.py` → `export_ondevice.py`.

## Current results (held-out test set)

| Condition | Model | Accuracy | Recall | Threshold |
|---|---|---|---|---|
| Heart disease | logistic_regression | **0.885** | **0.964** | 0.42 |
| Diabetes | random_forest | 0.701 | **0.852** | 0.29 |

**Recall is protected first** — a missed at-risk patient is the worst error, so model
selection and the tuned decision threshold optimise recall (≥0.85) above accuracy.
Diabetes accuracy sits at the Pima dataset's honest ceiling; it is *not* raised by
loosening the held-out evaluation. Full comparison in `ml/MODEL_RESULTS.md`, gate
results in `ml/TUNING_LOG.md`.

## Outputs — and how to consume them

`use_model.py` is a runnable reference for both paths:

```bash
python use_model.py               # both paths, side by side
python use_model.py --mode json   # framework-free path only
```

### 1. `ml/models/<condition>_latest.joblib` — fitted scikit-learn pipeline

```python
import sys, joblib, pandas as pd
sys.path.insert(0, "ml")          # required: the pipeline embeds preprocess._engineer
bundle = joblib.load("ml/models/heart_latest.joblib")
row = pd.DataFrame([patient])[bundle["feature_names"]]
prob = bundle["pipeline"].predict_proba(row)[:, 1][0]
at_risk = prob >= bundle["threshold"]
```

Bundle keys: `pipeline`, `threshold`, `feature_names`, `baseline`, `model_name`,
`version`, `created_at`, `test_metrics`.

> Requires scikit-learn of a compatible version, and `ml/` on `sys.path` (the pickle
> references the `preprocess` module). If that coupling is unwanted, use the JSON path.

### 2. `dist/ondevice/<condition>.json` — framework-free

No Python, no scikit-learn, no serving stack. Contains the fitted preprocessing
parameters and the model, so any language can reproduce the probabilities with plain
arithmetic:

| Key | Meaning |
|---|---|
| `numeric_cols` / `numeric_median` / `numeric_mean` / `numeric_scale` | numeric column order, median imputation, then standardisation |
| `categorical_cols` / `categorical` | one-hot categories (appended after the numeric block, in this order) |
| `model.type` | `logistic` (`coef`, `intercept`) or `random_forest` (`trees`) |
| `threshold` | recall-tuned decision threshold |
| `baseline` | per-feature "typical patient", for occlusion-based contributing factors |
| `test_metrics` | honest held-out metrics |

Also emitted: `conditions.json` (input schema: fields, ranges, units, options — enough
to build and validate a capture form) and `<condition>_parity.json`
(inputs → expected probability) so a port can prove itself correct.

Scoring order: engineer derived features → impute → scale → one-hot → model.

**Two subtleties any port must reproduce** (both are covered by the parity vectors):

1. `obese` / `hyperglycemic` are `(x >= k)` comparisons. Following pandas semantics, a
   comparison against a *missing* value is `False` → `0.0`. They are never
   median-imputed. Products/quotients (`glucose_bmi`, …) do propagate missing and then
   get imputed.
2. Random-forest tree inputs must be compared at **float32** precision — scikit-learn
   casts internally, and float64 comparisons flip branches near thresholds. Thresholds
   themselves stay float64.

The exporter reports max |replay − pipeline| on every run; it is currently `1.08e-08`
(diabetes) and `2.78e-17` (heart).

## Design invariants

- **Train/predict parity** — the *fitted* pipeline is serialised and reused; the
  preprocessing is never reimplemented for inference. `_engineer` in
  `ml/preprocess.py` is stateless so it behaves identically at train and predict time.
- **No test-set leakage in reported metrics** — the deployed bundle is refit on all
  data, so it is never re-scored on the held-out split. Honest metrics are computed
  during export *before* the full-data refit and stored in `test_metrics`.
- **Recall first** — see above.
- **Interpretability** — every score can be paired with contributing factors, derived
  by occluding each feature toward `baseline`.

## Data

Pima Indians Diabetes (768 rows) and UCI Cleveland Heart Disease (303 rows), fetched
from public mirrors by `ml/fetch_data.py`, which falls back to clearly-labelled
synthetic data with an identical schema if the network is unavailable (see
`data/SOURCES.json` for which was used). Schemas, class balance and data-quality notes
are in `data/README.md`.
