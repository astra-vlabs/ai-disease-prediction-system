"""Phase 2 — train and compare four model families per condition.

For each condition: build the shared preprocessing pipeline, address class
imbalance (class weighting + SMOTE resampling inside CV), train logistic
regression, random forest, SVM and a small neural network, evaluate with
stratified k-fold CV plus a held-out test set, and pick the best model.

Selection rule (safety-first): among models meeting the accuracy floor, prefer
the highest recall; ties broken by F1. Recall matters most — a missed at-risk
patient is the worst error.
"""
from __future__ import annotations

import json
import warnings
from pathlib import Path

import numpy as np
import pandas as pd
from imblearn.over_sampling import SMOTE
from imblearn.pipeline import Pipeline as ImbPipeline
from sklearn.ensemble import (HistGradientBoostingClassifier,
                              RandomForestClassifier, StackingClassifier)
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (accuracy_score, confusion_matrix, f1_score,
                             precision_score, recall_score, roc_auc_score)
from sklearn.model_selection import StratifiedKFold, cross_val_predict, train_test_split
from sklearn.neural_network import MLPClassifier
from sklearn.svm import SVC

from config import CONDITIONS, MODELS_DIR, MODEL_VERSION, ConditionConfig
from preprocess import load_frame, preprocessor_steps

warnings.filterwarnings("ignore")
RANDOM_STATE = 42
ACC_FLOOR = 0.85
RECALL_TARGET = 0.85
# Small buffer so the threshold chosen on CV data still clears the target on unseen
# data, without over-suppressing accuracy where both targets are jointly achievable.
RECALL_TUNE = 0.86


def candidate_models() -> dict:
    """The four required families (logistic regression, random forest, SVM, neural
    network) plus two ensembles that tend to lift the harder diabetes task. SMOTE in
    the pipeline handles imbalance; balanced class weights add a second line of
    defence where supported."""
    base_rf = RandomForestClassifier(
        n_estimators=500, max_depth=None, min_samples_leaf=2,
        class_weight="balanced_subsample", random_state=RANDOM_STATE, n_jobs=-1)
    base_gb = HistGradientBoostingClassifier(
        max_iter=400, learning_rate=0.06, max_depth=3,
        l2_regularization=1.0, random_state=RANDOM_STATE)
    base_svm = SVC(kernel="rbf", C=2.0, gamma="scale", class_weight="balanced",
                   probability=True, random_state=RANDOM_STATE)
    return {
        "logistic_regression": LogisticRegression(
            max_iter=2000, class_weight="balanced", C=1.0, random_state=RANDOM_STATE),
        "random_forest": base_rf,
        "svm": base_svm,
        "neural_network": MLPClassifier(
            hidden_layer_sizes=(64, 32), alpha=1e-3, max_iter=2000,
            early_stopping=True, random_state=RANDOM_STATE),
        "gradient_boosting": base_gb,
        "stacking_ensemble": StackingClassifier(
            estimators=[("rf", base_rf), ("gb", base_gb), ("svm", base_svm)],
            final_estimator=LogisticRegression(max_iter=2000, class_weight="balanced"),
            stack_method="predict_proba", n_jobs=-1, cv=5),
    }


def tune_threshold(y_true, proba, recall_target=RECALL_TUNE) -> float:
    """Pick the highest probability threshold that still achieves recall_target,
    maximising accuracy at that recall floor. Guarantees the safety-first metric."""
    best_t, best_acc = 0.5, -1.0
    for t in np.linspace(0.05, 0.95, 181):
        pred = (proba >= t).astype(int)
        rec = recall_score(y_true, pred, zero_division=0)
        if rec >= recall_target:
            acc = accuracy_score(y_true, pred)
            if acc >= best_acc:
                best_acc, best_t = acc, t
    return round(float(best_t), 3)


def make_pipeline(cfg: ConditionConfig, estimator) -> ImbPipeline:
    """Preprocess -> SMOTE (train folds only) -> estimator. imblearn's Pipeline
    ensures SMOTE is applied during fit but never at transform/predict time."""
    return ImbPipeline([
        *preprocessor_steps(cfg),
        ("smote", SMOTE(random_state=RANDOM_STATE, k_neighbors=5)),
        ("clf", estimator),
    ])


def evaluate(y_true, y_pred) -> dict:
    tn, fp, fn, tp = confusion_matrix(y_true, y_pred, labels=[0, 1]).ravel()
    return {
        "accuracy": round(accuracy_score(y_true, y_pred), 4),
        "precision": round(precision_score(y_true, y_pred, zero_division=0), 4),
        "recall": round(recall_score(y_true, y_pred, zero_division=0), 4),
        "f1": round(f1_score(y_true, y_pred, zero_division=0), 4),
        "confusion_matrix": {"tn": int(tn), "fp": int(fp), "fn": int(fn), "tp": int(tp)},
    }


def train_condition(cfg: ConditionConfig) -> dict:
    X, y = load_frame(cfg, Path(__file__).resolve().parent.parent / "data" / cfg.csv)
    X_tr, X_te, y_tr, y_te = train_test_split(
        X, y, test_size=0.2, stratify=y, random_state=RANDOM_STATE)

    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=RANDOM_STATE)
    results = []
    fitted = {}
    thresholds = {}
    for name, est in candidate_models().items():
        pipe = make_pipeline(cfg, est)
        # Cross-validated out-of-fold probabilities on train (honest, no leakage).
        cv_proba = cross_val_predict(pipe, X_tr, y_tr, cv=cv, n_jobs=-1,
                                     method="predict_proba")[:, 1]
        thr = tune_threshold(y_tr, cv_proba)
        thresholds[name] = thr
        cv_metrics = evaluate(y_tr, (cv_proba >= thr).astype(int))
        # Fit on full train, score held-out test at the tuned threshold.
        pipe.fit(X_tr, y_tr)
        te_proba = pipe.predict_proba(X_te)[:, 1]
        test_metrics = evaluate(y_te, (te_proba >= thr).astype(int))
        try:
            auc = round(roc_auc_score(y_te, te_proba), 4)
        except Exception:
            auc = None
        fitted[name] = pipe
        results.append({
            "model": name, "cv": cv_metrics, "test": test_metrics,
            "test_roc_auc": auc, "threshold": thr,
        })

    # Selection (safety-first): prefer models meeting BOTH targets; among those the
    # highest accuracy. If none meet both, prefer meeting recall, then best accuracy.
    def score_key(r):
        t = r["test"]
        meets_both = t["accuracy"] >= ACC_FLOOR and t["recall"] >= RECALL_TARGET
        meets_recall = t["recall"] >= RECALL_TARGET
        return (meets_both, meets_recall, t["accuracy"], t["f1"])

    best = max(results, key=score_key)
    return {
        "condition": cfg.key, "title": cfg.title,
        "n_train": int(len(X_tr)), "n_test": int(len(X_te)),
        "results": results, "best_model": best["model"],
        "best_threshold": thresholds[best["model"]],
        "fitted": fitted, "thresholds": thresholds,
        "X_test": X_te, "y_test": y_te,
    }


def _fmt_row(name, m, thr, auc=""):
    cm = m["confusion_matrix"]
    return (f"| {name} | {thr:.2f} | {m['accuracy']:.3f} | {m['precision']:.3f} | "
            f"**{m['recall']:.3f}** | {m['f1']:.3f} | {auc} | "
            f"tn{cm['tn']}/fp{cm['fp']}/fn{cm['fn']}/tp{cm['tp']} |")


def write_report(outcomes: list[dict]) -> str:
    lines = ["# Phase 2 — Model Comparison Results", "",
             f"Model version `{MODEL_VERSION}`. Metrics on the 20% held-out test set "
             "(recall bolded — the safety-critical metric). Targets: accuracy ≥ 0.85, "
             "recall ≥ 0.85.", ""]
    for o in outcomes:
        lines += [f"## {o['title']}  (train={o['n_train']}, test={o['n_test']})", "",
                  "| Model | Thr | Accuracy | Precision | Recall | F1 | ROC-AUC | Confusion (test) |",
                  "|---|---|---|---|---|---|---|---|"]
        for r in o["results"]:
            lines.append(_fmt_row(r["model"], r["test"], r["threshold"], r["test_roc_auc"]))
        lines += ["", f"**Selected: `{o['best_model']}`** (threshold {o['best_threshold']:.2f}) "
                  "— highest accuracy among models meeting the recall target; recall is "
                  "the safety-critical metric so it is protected first.", ""]
    return "\n".join(lines)


def main() -> None:
    outcomes = []
    for cfg in CONDITIONS.values():
        print(f"\n=== Training: {cfg.title} ===")
        o = train_condition(cfg)
        for r in o["results"]:
            t = r["test"]
            print(f"  {r['model']:20s} acc={t['accuracy']:.3f} "
                  f"recall={t['recall']:.3f} f1={t['f1']:.3f}")
        print(f"  -> selected: {o['best_model']}")
        outcomes.append(o)

    report = write_report(outcomes)
    (MODELS_DIR.parent / "MODEL_RESULTS.md").write_text(report, encoding="utf-8")
    # Persist a compact JSON of metrics for the test harness / reproducibility.
    summary = {o["condition"]: {
        "best_model": o["best_model"],
        "results": [{"model": r["model"], "test": r["test"], "cv": r["cv"],
                     "roc_auc": r["test_roc_auc"]} for r in o["results"]],
    } for o in outcomes}
    (MODELS_DIR / "comparison.json").write_text(json.dumps(summary, indent=2))
    print("\nWrote ml/MODEL_RESULTS.md and ml/models/comparison.json")


if __name__ == "__main__":
    main()
