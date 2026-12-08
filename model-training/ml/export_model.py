"""Phase 4 — retrain the selected model per condition on ALL data and serialise a
versioned bundle (fitted pipeline + tuned threshold + metadata) for serving.

Kept separate from train.py (comparison) so the served artefact is reproducible and
self-describing. The exact preprocessing pipeline travels inside the bundle, so the
model always sees data in the same shape it was trained on.
"""
from __future__ import annotations

import json
from datetime import datetime, timezone
from pathlib import Path

import joblib

from config import CONDITIONS, MODELS_DIR, MODEL_VERSION
from preprocess import load_frame
from train import candidate_models, make_pipeline, tune_threshold, evaluate
from sklearn.model_selection import StratifiedKFold, cross_val_predict, train_test_split

RANDOM_STATE = 42


def export_condition(cfg, chosen_model: str, created_at: str) -> dict:
    X, y = load_frame(cfg, MODELS_DIR.parent.parent / "data" / cfg.csv)
    X_tr, X_te, y_tr, y_te = train_test_split(
        X, y, test_size=0.2, stratify=y, random_state=RANDOM_STATE)

    est = candidate_models()[chosen_model]
    pipe = make_pipeline(cfg, est)

    # Recompute the tuned threshold from honest out-of-fold probabilities on train.
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=RANDOM_STATE)
    cv_proba = cross_val_predict(pipe, X_tr, y_tr, cv=cv, n_jobs=-1,
                                 method="predict_proba")[:, 1]
    threshold = tune_threshold(y_tr, cv_proba)

    # Held-out metrics at that threshold (the numbers we advertise).
    pipe.fit(X_tr, y_tr)
    te_proba = pipe.predict_proba(X_te)[:, 1]
    test_metrics = evaluate(y_te, (te_proba >= threshold).astype(int))

    # Final artefact is trained on ALL available data for best deployment quality.
    final = make_pipeline(cfg, candidate_models()[chosen_model])
    final.fit(X, y)

    # "Typical patient" baseline used for occlusion-based contributing-factor
    # attribution at serve time (median for numeric, mode for categorical).
    baseline = {}
    for f in cfg.fields:
        col = X[f.name]
        baseline[f.name] = float(col.median()) if f.kind == "numeric" \
            else float(col.mode().iloc[0])

    bundle = {
        "condition": cfg.key,
        "title": cfg.title,
        "model_name": chosen_model,
        "version": MODEL_VERSION,
        "created_at": created_at,
        "threshold": threshold,
        "feature_names": cfg.feature_names,
        "baseline": baseline,
        "pipeline": final,
        "test_metrics": test_metrics,
    }
    out = MODELS_DIR / f"{cfg.key}_v{MODEL_VERSION}.joblib"
    joblib.dump(bundle, out)
    # Also drop a stable-name copy the API loads by default.
    joblib.dump(bundle, MODELS_DIR / f"{cfg.key}_latest.joblib")

    meta = {k: v for k, v in bundle.items() if k != "pipeline"}
    return {"file": out.name, "meta": meta}


def main(selection: dict | None = None) -> None:
    created_at = datetime.now(timezone.utc).isoformat()
    if selection is None:
        comp = json.loads((MODELS_DIR / "comparison.json").read_text())
        selection = {k: v["best_model"] for k, v in comp.items()}

    manifest = {"version": MODEL_VERSION, "created_at": created_at, "models": {}}
    for key, cfg in CONDITIONS.items():
        chosen = selection[key]
        print(f"Exporting {cfg.title}: {chosen}")
        info = export_condition(cfg, chosen, created_at)
        manifest["models"][key] = info["meta"]
        m = info["meta"]["test_metrics"]
        print(f"  -> {info['file']}  acc={m['accuracy']:.3f} recall={m['recall']:.3f} "
              f"thr={info['meta']['threshold']:.2f}")

    (MODELS_DIR / "manifest.json").write_text(json.dumps(manifest, indent=2))
    print(f"\nWrote manifest.json (version {MODEL_VERSION})")


if __name__ == "__main__":
    main()
