"""Standalone consumer example — scores a patient WITHOUT the api/ service.

Demonstrates the two supported ways to consume this package's outputs:

  1. `joblib`  — load ml/models/<condition>_latest.joblib and call the fitted
     scikit-learn pipeline directly (needs scikit-learn, same version family).
  2. `json`    — replay dist/ondevice/<condition>.json with plain arithmetic
     (needs nothing but a JSON parser; this is the reference implementation any
     language can port — Dart/Kotlin/Swift/JS).

Run:
    python use_model.py                    # both modes, both conditions
    python use_model.py --mode json        # framework-free path only
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent
MODELS_DIR = ROOT / "ml" / "models"
ONDEVICE_DIR = Path(
    __import__("os").environ.get("AIDP_ONDEVICE_OUT", ROOT / "dist" / "ondevice"))

# A clearly high-risk and a clearly low-risk patient per condition.
SAMPLES = {
    "diabetes": {
        "high": {"Pregnancies": 8, "Glucose": 197, "BloodPressure": 92,
                 "SkinThickness": 45, "Insulin": 543, "BMI": 44.5,
                 "DiabetesPedigreeFunction": 1.4, "Age": 58},
        "low": {"Pregnancies": 1, "Glucose": 85, "BloodPressure": 66,
                "SkinThickness": 20, "Insulin": 90, "BMI": 22.1,
                "DiabetesPedigreeFunction": 0.2, "Age": 24},
    },
    "heart": {
        "high": {"age": 66, "sex": 1, "cp": 3, "trestbps": 170, "chol": 320,
                 "fbs": 1, "restecg": 2, "thalach": 108, "exang": 1,
                 "oldpeak": 3.6, "slope": 2, "ca": 3, "thal": 3},
        "low": {"age": 34, "sex": 0, "cp": 0, "trestbps": 112, "chol": 180,
                "fbs": 0, "restecg": 0, "thalach": 184, "exang": 0,
                "oldpeak": 0.0, "slope": 0, "ca": 0, "thal": 1},
    },
}


def band(prob: float) -> str:
    return "low" if prob < 0.34 else ("moderate" if prob < 0.67 else "high")


# --------------------------- 1. joblib pipeline ------------------------------
def predict_joblib(condition: str, patient: dict) -> tuple[float, float]:
    """The pickled pipeline embeds a FunctionTransformer over `preprocess._engineer`,
    so `ml/` must be importable to unpickle it. (The JSON path below has no such
    dependency — that is the point of it.)"""
    import sys
    sys.path.insert(0, str(ROOT / "ml"))

    import joblib
    import pandas as pd

    bundle = joblib.load(MODELS_DIR / f"{condition}_latest.joblib")
    row = pd.DataFrame([patient])[bundle["feature_names"]]
    prob = float(bundle["pipeline"].predict_proba(row)[:, 1][0])
    return prob, bundle["threshold"]


# ------------------- 2. framework-free JSON replay ---------------------------
def _engineer(raw: dict) -> dict:
    """Mirrors ml/preprocess.py `_engineer`. Pure arithmetic — port this as-is.

    Note the pandas semantics reproduced here: a `>=` comparison against a missing
    value is False (so `obese`/`hyperglycemic` become 0.0, they are NOT imputed),
    while products/quotients propagate missing.
    """
    out = dict(raw)
    g = raw.get

    def mul(a, b, div):
        return None if a is None or b is None else a * b / div

    keys = set(raw)
    if {"Glucose", "BMI"} <= keys:
        out["glucose_bmi"] = mul(g("Glucose"), g("BMI"), 1000)
    if {"Glucose", "Age"} <= keys:
        out["glucose_age"] = mul(g("Glucose"), g("Age"), 1000)
    if {"Insulin", "Glucose"} <= keys:
        ins, glu = g("Insulin"), g("Glucose")
        out["insulin_glucose"] = None if ins is None or glu is None else ins / (glu + 1.0)
    if "BMI" in keys:
        b = g("BMI")
        out["obese"] = 1.0 if (b is not None and b >= 30) else 0.0
    if "Glucose" in keys:
        gl = g("Glucose")
        out["hyperglycemic"] = 1.0 if (gl is not None and gl >= 140) else 0.0
    if {"age", "thalach"} <= keys:
        a, th = g("age"), g("thalach")
        out["hr_reserve"] = None if a is None or th is None else (220 - a) - th
    if {"oldpeak", "age"} <= keys:
        out["oldpeak_age"] = mul(g("oldpeak"), g("age"), 100)
    return out


def _to_float32(x: float) -> float:
    """Round to float32 — scikit-learn casts tree inputs to float32 internally, so
    branch decisions must be made at that precision to match exactly."""
    import struct
    return struct.unpack("f", struct.pack("f", x))[0]


def predict_json(condition: str, patient: dict) -> tuple[float, float]:
    art = json.loads((ONDEVICE_DIR / f"{condition}.json").read_text())
    eng = _engineer(patient)

    vec = []
    for i, col in enumerate(art["numeric_cols"]):
        v = eng.get(col)
        if v is None or (isinstance(v, float) and math.isnan(v)):
            v = art["numeric_median"][i]
        vec.append((v - art["numeric_mean"][i]) / art["numeric_scale"][i])
    for col in art["categorical_cols"]:
        spec = art["categorical"][col]
        raw_v = patient.get(col)
        if raw_v is None or (isinstance(raw_v, float) and math.isnan(raw_v)):
            raw_v = spec["impute"]
        vec.extend(1.0 if c == raw_v else 0.0 for c in spec["categories"])

    m = art["model"]
    if m["type"] == "logistic":
        z = sum(c * x for c, x in zip(m["coef"], vec)) + m["intercept"]
        prob = 1.0 / (1.0 + math.exp(-z))
    elif m["type"] == "random_forest":
        xf = [_to_float32(x) for x in vec]
        total = 0.0
        for tr in m["trees"]:
            node = 0
            while tr["l"][node] != -1:
                node = tr["l"][node] if xf[tr["f"][node]] <= tr["t"][node] \
                    else tr["r"][node]
            total += tr["p"][node]
        prob = total / len(m["trees"])
    else:
        raise ValueError(m["type"])
    return prob, art["threshold"]


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--mode", choices=["joblib", "json", "both"], default="both")
    args = p.parse_args()

    have_json = ONDEVICE_DIR.exists()
    if args.mode in ("json", "both") and not have_json:
        print(f"! {ONDEVICE_DIR} not found — run: python ml/export_ondevice.py")
        if args.mode == "json":
            return 1

    print(f"{'condition/case':20s} {'joblib':>10s} {'json':>10s} {'agree':>7s} {'band':>9s}")
    ok = True
    for condition, cases in SAMPLES.items():
        for label, patient in cases.items():
            jb = pj = None
            if args.mode in ("joblib", "both"):
                jb, thr = predict_joblib(condition, patient)
            if args.mode in ("json", "both") and have_json:
                pj, thr = predict_json(condition, patient)
            agree = "-" if (jb is None or pj is None) else \
                ("yes" if abs(jb - pj) < 1e-6 else "NO")
            if agree == "NO":
                ok = False
            shown = jb if jb is not None else pj
            print(f"{condition + '/' + label:20s} "
                  f"{('%.4f' % jb) if jb is not None else '-':>10s} "
                  f"{('%.4f' % pj) if pj is not None else '-':>10s} "
                  f"{agree:>7s} {band(shown):>9s}")
    print("\nBoth paths agree." if ok else "\nMISMATCH between paths!")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
