"""Export each model to a compact, framework-free JSON for on-device / embedded use.

We extract the *fitted* preprocessing parameters (imputation medians, scaler mean/scale,
one-hot categories) and the model parameters (LR weights, or RF tree tables) from the
same pipeline used at training time, so any consumer that replays them reproduces the
scikit-learn probabilities exactly. No Python or serving stack required downstream.

Also emits parity vectors (inputs -> expected probability) so a consumer in any
language can prove its implementation matches.

Run:
    python ml/export_ondevice.py                 # -> dist/ondevice/
    python ml/export_ondevice.py --out <dir>     # custom destination
    AIDP_ONDEVICE_OUT=<dir> python ml/export_ondevice.py
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path

import joblib
import numpy as np
from sklearn.model_selection import train_test_split

from config import CONDITIONS, MODELS_DIR
from preprocess import _engineer, load_frame

ROOT = Path(__file__).resolve().parent.parent
# Destination is configurable so this package stays independent of any consumer
# (Flutter app, web bundle, another service). Default: <repo>/dist/ondevice.
_DEFAULT_OUT = ROOT / "dist" / "ondevice"
ASSETS = Path(os.environ.get("AIDP_ONDEVICE_OUT", _DEFAULT_OUT))
RANDOM_STATE = 42


def _column_transformer(pipeline):
    return pipeline.named_steps["columns"]


def extract(cfg) -> dict:
    bundle = joblib.load(MODELS_DIR / f"{cfg.key}_latest.joblib")
    pipe = bundle["pipeline"]
    ct = _column_transformer(pipe)

    num_cols, cat_cols = [], []
    num_median, num_mean, num_scale = [], [], []
    cat = {}
    for name, trans, cols in ct.transformers_:
        if name == "num":
            num_cols = list(cols)
            num_median = trans.named_steps["impute"].statistics_.tolist()
            num_mean = trans.named_steps["scale"].mean_.tolist()
            num_scale = trans.named_steps["scale"].scale_.tolist()
        elif name == "cat" and len(cols) > 0:
            cat_cols = list(cols)
            imp = trans.named_steps["impute"].statistics_.tolist()
            cats = [c.tolist() for c in trans.named_steps["onehot"].categories_]
            for col, fill, categories in zip(cat_cols, imp, cats):
                cat[col] = {"impute": fill, "categories": categories}

    clf = pipe.named_steps["clf"]
    model = _extract_model(clf)

    return {
        "condition": cfg.key,
        "title": cfg.title,
        "model_name": bundle["model_name"],
        "version": bundle["version"],
        "threshold": bundle["threshold"],
        "raw_features": cfg.feature_names,
        "zero_as_missing": cfg.zero_as_missing,
        "numeric_cols": num_cols,          # order fed to scaler (incl. engineered)
        "numeric_median": num_median,
        "numeric_mean": num_mean,
        "numeric_scale": num_scale,
        "categorical_cols": cat_cols,      # one-hot appended after numeric, in this order
        "categorical": cat,
        "baseline": bundle["baseline"],    # per raw feature: for occlusion factors
        "model": model,
        "test_metrics": bundle["test_metrics"],
    }


def _extract_model(clf) -> dict:
    kind = type(clf).__name__
    if kind == "LogisticRegression":
        return {"type": "logistic",
                "coef": clf.coef_[0].tolist(),
                "intercept": float(clf.intercept_[0])}
    if kind == "RandomForestClassifier":
        trees = []
        for est in clf.estimators_:
            t = est.tree_
            # value[:, 0, :] are class counts at each node; normalise to P(class=1).
            val = t.value[:, 0, :]
            p1 = (val[:, 1] / val.sum(axis=1)).tolist()
            trees.append({
                "l": t.children_left.tolist(),
                "r": t.children_right.tolist(),
                "f": t.feature.tolist(),
                "t": t.threshold.tolist(),
                "p": [round(x, 6) for x in p1],
            })
        return {"type": "random_forest", "trees": trees}
    raise ValueError(f"On-device export not implemented for {kind}")


# ----------------------- pure-python reference (mirrors Dart) ------------------
def transform_vector(art: dict, raw: dict) -> np.ndarray:
    import pandas as pd
    eng = _engineer(pd.DataFrame([raw])).iloc[0].to_dict()
    vec = []
    for i, col in enumerate(art["numeric_cols"]):
        v = eng.get(col)
        if v is None or (isinstance(v, float) and np.isnan(v)):
            v = art["numeric_median"][i]
        vec.append((v - art["numeric_mean"][i]) / art["numeric_scale"][i])
    for col in art["categorical_cols"]:
        spec = art["categorical"][col]
        raw_v = raw.get(col, None)
        if raw_v is None or (isinstance(raw_v, float) and np.isnan(raw_v)):
            raw_v = spec["impute"]  # most-frequent imputation before one-hot
        for c in spec["categories"]:
            vec.append(1.0 if raw_v == c else 0.0)
    return np.array(vec)


def predict_proba_ref(art: dict, raw: dict) -> float:
    x = transform_vector(art, raw)
    m = art["model"]
    if m["type"] == "logistic":
        z = float(np.dot(m["coef"], x) + m["intercept"])
        return 1.0 / (1.0 + np.exp(-z))
    if m["type"] == "random_forest":
        # sklearn casts tree inputs to float32 internally; replicate so branch
        # decisions match exactly (Dart uses Float32List for the same effect).
        xf = np.float32(x).astype(np.float64)
        total = 0.0
        for tr in m["trees"]:
            node = 0
            while tr["l"][node] != -1:
                node = tr["l"][node] if xf[tr["f"][node]] <= tr["t"][node] \
                    else tr["r"][node]
            total += tr["p"][node]
        return total / len(m["trees"])
    raise ValueError(m["type"])


def export_conditions() -> None:
    """Emit the input schema (fields/ranges/options) so a consumer can build and
    validate its own capture form without importing this package."""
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
    (ASSETS / "conditions.json").write_text(json.dumps(out))


def main() -> None:
    global ASSETS
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", default=None,
                        help="destination directory for the exported artefacts")
    args = parser.parse_args()
    if args.out:
        ASSETS = Path(args.out)
    ASSETS.mkdir(parents=True, exist_ok=True)

    export_conditions()
    manifest = {}
    for cfg in CONDITIONS.values():
        art = extract(cfg)
        out = ASSETS / f"{cfg.key}.json"
        out.write_text(json.dumps(art))
        size_kb = out.stat().st_size / 1024
        manifest[cfg.key] = {"file": out.name, "size_kb": round(size_kb, 1)}

        # Parity check against the fitted pipeline on the held-out split.
        bundle = joblib.load(MODELS_DIR / f"{cfg.key}_latest.joblib")
        X, y = load_frame(cfg, ROOT / "data" / cfg.csv)
        _, X_te, _, _ = train_test_split(
            X, y, test_size=0.2, stratify=y, random_state=RANDOM_STATE)
        max_err = 0.0
        vectors = []
        for _, row in X_te.iterrows():
            raw = row.to_dict()
            ref = predict_proba_ref(art, raw)
            true = float(bundle["pipeline"].predict_proba(
                X_te.loc[[row.name]][cfg.feature_names])[:, 1][0])
            max_err = max(max_err, abs(ref - true))
        # Save parity vectors so any consumer can self-test its implementation.
        for _, row in X_te.head(12).iterrows():
            raw = {k: (None if (isinstance(v, float) and np.isnan(v)) else v)
                   for k, v in row.to_dict().items()}
            vectors.append({"inputs": raw,
                            "expected": round(predict_proba_ref(art, row.to_dict()), 6)})
        (ASSETS / f"{cfg.key}_parity.json").write_text(json.dumps(vectors))
        print(f"{cfg.key}: {size_kb:7.1f} KB  max|ref-pipeline|={max_err:.2e}  "
              f"({art['model_name']})")

    (ASSETS / "manifest.json").write_text(json.dumps(manifest, indent=2))
    print(f"\nWrote on-device artefacts to {ASSETS}")


if __name__ == "__main__":
    main()
