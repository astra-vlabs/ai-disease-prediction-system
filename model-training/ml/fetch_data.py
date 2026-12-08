"""Fetch the two pilot datasets (Pima diabetes, UCI Cleveland heart) into data/.

Tries well-known public mirrors first. If a download is not possible (no network),
generates a clearly-labelled *synthetic* dataset with the identical schema so the
rest of the pipeline is fully runnable. Synthetic data is marked in data/SOURCES.json.
"""
from __future__ import annotations

import io
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd

DATA_DIR = Path(__file__).resolve().parent.parent / "data"
DATA_DIR.mkdir(parents=True, exist_ok=True)

# Deterministic synthetic generation
RNG = np.random.default_rng(42)

DIABETES_COLS = [
    "Pregnancies", "Glucose", "BloodPressure", "SkinThickness",
    "Insulin", "BMI", "DiabetesPedigreeFunction", "Age", "Outcome",
]

# UCI Cleveland processed heart columns (14 attributes)
HEART_COLS = [
    "age", "sex", "cp", "trestbps", "chol", "fbs", "restecg",
    "thalach", "exang", "oldpeak", "slope", "ca", "thal", "target",
]

PIMA_URLS = [
    "https://raw.githubusercontent.com/jbrownlee/Datasets/master/pima-indians-diabetes.data.csv",
    "https://raw.githubusercontent.com/plotly/datasets/master/diabetes.csv",
]
HEART_URLS = [
    "https://archive.ics.uci.edu/ml/machine-learning-databases/heart-disease/processed.cleveland.data",
]


def _try_download(urls: list[str]) -> str | None:
    try:
        import requests
    except Exception:
        return None
    for url in urls:
        try:
            r = requests.get(url, timeout=15)
            if r.status_code == 200 and len(r.text) > 200:
                return r.text
        except Exception:
            continue
    return None


def fetch_diabetes() -> tuple[pd.DataFrame, bool]:
    raw = _try_download(PIMA_URLS)
    if raw is not None:
        df = pd.read_csv(io.StringIO(raw), header=None)
        if df.shape[1] == 9:
            # jbrownlee mirror has no header
            df.columns = DIABETES_COLS
        else:
            df = pd.read_csv(io.StringIO(raw))
            df.columns = DIABETES_COLS[: df.shape[1]]
        return df, False
    return _synth_diabetes(), True


def fetch_heart() -> tuple[pd.DataFrame, bool]:
    raw = _try_download(HEART_URLS)
    if raw is not None:
        df = pd.read_csv(io.StringIO(raw), header=None, na_values="?")
        df.columns = HEART_COLS
        # Cleveland target is 0..4 (severity); collapse to binary at-risk (>0)
        df["target"] = (df["target"].fillna(0) > 0).astype(int)
        return df, False
    return _synth_heart(), True


def _synth_diabetes(n: int = 768) -> pd.DataFrame:
    """Synthetic Pima-like data. Risk rises with glucose, BMI, age, pedigree."""
    preg = RNG.poisson(3.8, n).clip(0, 17)
    glucose = RNG.normal(121, 32, n).clip(44, 199)
    bp = RNG.normal(69, 19, n).clip(24, 122)
    skin = RNG.normal(20, 16, n).clip(0, 99)
    insulin = RNG.gamma(2.0, 40, n).clip(0, 846)
    bmi = RNG.normal(32, 7.9, n).clip(18, 67)
    dpf = RNG.gamma(2.0, 0.24, n).clip(0.08, 2.42)
    age = RNG.normal(33, 11.8, n).clip(21, 81)
    # Inject the missing-as-zero quirk of the real dataset
    for arr, frac in ((glucose, 0.01), (bp, 0.05), (skin, 0.30), (insulin, 0.49), (bmi, 0.01)):
        mask = RNG.random(n) < frac
        arr[mask] = 0
    z = (
        0.035 * (glucose - 120) + 0.06 * (bmi - 32) + 0.03 * (age - 33)
        + 1.1 * (dpf - 0.5) + 0.10 * preg - 0.6
    )
    prob = 1 / (1 + np.exp(-z))
    outcome = (RNG.random(n) < prob).astype(int)
    df = pd.DataFrame({
        "Pregnancies": preg, "Glucose": glucose.round(0), "BloodPressure": bp.round(0),
        "SkinThickness": skin.round(0), "Insulin": insulin.round(0), "BMI": bmi.round(1),
        "DiabetesPedigreeFunction": dpf.round(3), "Age": age.round(0).astype(int),
        "Outcome": outcome,
    })
    return df


def _synth_heart(n: int = 303) -> pd.DataFrame:
    """Synthetic Cleveland-like data. Risk rises with age, cp, oldpeak, ca, thal."""
    age = RNG.normal(54, 9, n).clip(29, 77)
    sex = RNG.binomial(1, 0.68, n)
    cp = RNG.integers(0, 4, n)
    trestbps = RNG.normal(131, 17.5, n).clip(94, 200)
    chol = RNG.normal(246, 51, n).clip(126, 564)
    fbs = RNG.binomial(1, 0.15, n)
    restecg = RNG.integers(0, 3, n)
    thalach = RNG.normal(149, 22.9, n).clip(71, 202)
    exang = RNG.binomial(1, 0.33, n)
    oldpeak = RNG.gamma(1.4, 0.75, n).clip(0, 6.2)
    slope = RNG.integers(0, 3, n)
    ca = RNG.integers(0, 4, n)
    thal = RNG.choice([1, 2, 3], n, p=[0.55, 0.07, 0.38])
    z = (
        0.03 * (age - 54) + 0.6 * sex + 0.5 * cp + 0.02 * (trestbps - 130)
        + 0.7 * oldpeak + 0.9 * ca + 0.8 * (thal == 3) + 0.7 * exang
        - 0.03 * (thalach - 150) - 3.2
    )
    prob = 1 / (1 + np.exp(-z))
    target = (RNG.random(n) < prob).astype(int)
    df = pd.DataFrame({
        "age": age.round(0).astype(int), "sex": sex, "cp": cp,
        "trestbps": trestbps.round(0), "chol": chol.round(0), "fbs": fbs,
        "restecg": restecg, "thalach": thalach.round(0), "exang": exang,
        "oldpeak": oldpeak.round(1), "slope": slope, "ca": ca, "thal": thal,
        "target": target,
    })
    return df


def main() -> None:
    sources = {}
    dia, dia_synth = fetch_diabetes()
    dia.to_csv(DATA_DIR / "diabetes.csv", index=False)
    sources["diabetes"] = {
        "file": "diabetes.csv", "rows": int(len(dia)),
        "synthetic": dia_synth,
        "origin": "synthetic (network unavailable)" if dia_synth else "Pima Indians Diabetes (public mirror)",
    }
    heart, heart_synth = fetch_heart()
    heart.to_csv(DATA_DIR / "heart.csv", index=False)
    sources["heart"] = {
        "file": "heart.csv", "rows": int(len(heart)),
        "synthetic": heart_synth,
        "origin": "synthetic (network unavailable)" if heart_synth else "UCI Cleveland Heart Disease",
    }
    (DATA_DIR / "SOURCES.json").write_text(json.dumps(sources, indent=2))
    for name, meta in sources.items():
        print(f"{name}: {meta['rows']} rows -> {meta['file']} "
              f"({'SYNTHETIC' if meta['synthetic'] else 'real'})")


if __name__ == "__main__":
    main()
