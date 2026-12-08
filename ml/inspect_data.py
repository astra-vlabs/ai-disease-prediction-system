"""Inspect both datasets and emit data/README.md documenting schema, balance, quality."""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
import pandas as pd

DATA_DIR = Path(__file__).resolve().parent.parent / "data"

# Columns where a physiological 0 actually means "missing" in the Pima dataset
DIABETES_ZERO_AS_MISSING = ["Glucose", "BloodPressure", "SkinThickness", "Insulin", "BMI"]

DIABETES_DESC = {
    "Pregnancies": "Number of times pregnant",
    "Glucose": "Plasma glucose concentration (2h oral glucose tolerance test)",
    "BloodPressure": "Diastolic blood pressure (mm Hg)",
    "SkinThickness": "Triceps skin fold thickness (mm)",
    "Insulin": "2-Hour serum insulin (mu U/ml)",
    "BMI": "Body mass index (kg/m^2)",
    "DiabetesPedigreeFunction": "Diabetes pedigree function (genetic risk score)",
    "Age": "Age (years)",
    "Outcome": "TARGET — 1 = diabetes, 0 = no diabetes",
}
HEART_DESC = {
    "age": "Age (years)",
    "sex": "Sex (1 = male, 0 = female)",
    "cp": "Chest pain type (0-3)",
    "trestbps": "Resting blood pressure (mm Hg)",
    "chol": "Serum cholesterol (mg/dl)",
    "fbs": "Fasting blood sugar > 120 mg/dl (1 true, 0 false)",
    "restecg": "Resting ECG results (0-2)",
    "thalach": "Maximum heart rate achieved",
    "exang": "Exercise-induced angina (1 yes, 0 no)",
    "oldpeak": "ST depression induced by exercise relative to rest",
    "slope": "Slope of the peak exercise ST segment (0-2)",
    "ca": "Number of major vessels (0-3) coloured by fluoroscopy",
    "thal": "Thalassemia (1 normal, 2 fixed defect, 3 reversible defect)",
    "target": "TARGET — 1 = heart disease present, 0 = absent",
}


def _describe(df: pd.DataFrame, target: str, descs: dict, zero_missing: list[str]) -> str:
    lines = []
    n = len(df)
    pos = int(df[target].sum())
    lines.append(f"- **Rows:** {n}")
    lines.append(f"- **Features:** {df.shape[1] - 1}  |  **Target:** `{target}`")
    lines.append(f"- **Class balance:** at-risk={pos} ({pos/n:.1%}), not-at-risk={n-pos} ({(n-pos)/n:.1%})")
    nan_total = int(df.isna().sum().sum())
    lines.append(f"- **Explicit missing (NaN) cells:** {nan_total}")
    if zero_missing:
        z = {c: int((df[c] == 0).sum()) for c in zero_missing if c in df.columns}
        z = {k: v for k, v in z.items() if v}
        if z:
            lines.append(f"- **Zeros treated as missing** (physiologically impossible): "
                         + ", ".join(f"`{k}`={v}" for k, v in z.items()))
    lines.append("")
    lines.append("| Feature | Description | Min | Max | Mean | Missing |")
    lines.append("|---|---|---|---|---|---|")
    for c in df.columns:
        miss = int(df[c].isna().sum())
        if c in zero_missing:
            miss += int((df[c] == 0).sum())
        lines.append(
            f"| `{c}` | {descs.get(c, '')} | {df[c].min():g} | {df[c].max():g} "
            f"| {df[c].mean():.2f} | {miss} |"
        )
    return "\n".join(lines)


def main() -> None:
    sources = json.loads((DATA_DIR / "SOURCES.json").read_text())
    dia = pd.read_csv(DATA_DIR / "diabetes.csv")
    heart = pd.read_csv(DATA_DIR / "heart.csv")

    def synth_note(key):
        return " *(SYNTHETIC — generated, network was unavailable)*" if sources[key]["synthetic"] else ""

    md = f"""# Datasets

Two established public datasets back the pilot's two conditions. Both are loaded,
described and validated here. The exact same preprocessing pipeline
(`ml/preprocess.py`) is applied at training and prediction time.

## Diabetes — Pima Indians Diabetes{synth_note('diabetes')}

Origin: {sources['diabetes']['origin']}. All patients are females of Pima Indian
heritage, aged 21+. The dataset's well-known quirk is that several columns use
**0 to encode a missing measurement** (a glucose or BMI of 0 is impossible); the
pipeline imputes these.

{_describe(dia, 'Outcome', DIABETES_DESC, DIABETES_ZERO_AS_MISSING)}

## Heart Disease — UCI Cleveland{synth_note('heart')}

Origin: {sources['heart']['origin']}. The original target is a 0–4 severity grade;
following standard practice it is collapsed to **binary at-risk (>0) vs not (0)**.

{_describe(heart, 'target', HEART_DESC, [])}

## Notes on data quality

- Diabetes: `Insulin` and `SkinThickness` have a large share of 0-as-missing
  values; median imputation inside the pipeline handles these without leaking
  test information (fit on train folds only).
- Heart: a handful of `ca`/`thal` cells are missing (`?` in the raw file) and are
  imputed. Categorical fields (`cp`, `restecg`, `slope`, `thal`) are one-hot encoded.
- Both targets are moderately imbalanced toward the not-at-risk class, which is why
  Phase 2 applies class weighting / resampling and evaluates on **recall** first.
"""
    (DATA_DIR / "README.md").write_text(md, encoding="utf-8")
    print("Wrote data/README.md")
    print(f"diabetes: {dia.shape}, positives={int(dia['Outcome'].sum())}")
    print(f"heart: {heart.shape}, positives={int(heart['target'].sum())}")


if __name__ == "__main__":
    main()
