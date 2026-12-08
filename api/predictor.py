"""Loads model bundles and produces predictions + interpretable contributing factors.

The same fitted pipeline (preprocessing + model) that was trained is used here — no
reimplementation of preprocessing — guaranteeing train/predict parity.
"""
from __future__ import annotations

import sys
from pathlib import Path

import joblib
import pandas as pd

# Make the ml package importable so joblib can resolve the pipeline's custom
# FunctionTransformer (_engineer) referenced inside the serialised bundle.
ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "ml"))

from config import CONDITIONS, MODELS_DIR, band_for  # noqa: E402


class ConditionModel:
    def __init__(self, key: str):
        self.key = key
        self.cfg = CONDITIONS[key]
        bundle = joblib.load(MODELS_DIR / f"{key}_latest.joblib")
        self.pipeline = bundle["pipeline"]
        self.threshold = bundle["threshold"]
        self.version = bundle["version"]
        self.model_name = bundle["model_name"]
        self.baseline = bundle["baseline"]
        self.metrics = bundle["test_metrics"]

    def _proba(self, rows: pd.DataFrame) -> pd.Series:
        return self.pipeline.predict_proba(rows[self.cfg.feature_names])[:, 1]

    def contributing_factors(self, row: dict, base_prob: float, top: int = 4) -> list[dict]:
        """Occlusion attribution: for each feature, replace the patient's value with
        the population baseline and measure how much the risk probability drops. A
        large positive drop means that feature pushed the patient toward risk."""
        contribs = []
        for f in self.cfg.fields:
            probe = dict(row)
            probe[f.name] = self.baseline[f.name]
            probe_prob = float(self._proba(pd.DataFrame([probe]))[0])
            delta = base_prob - probe_prob  # >0 => raised risk
            if delta > 0.001:
                if f.kind == "categorical" and f.options:
                    val = f.options.get(int(row[f.name]), row[f.name])
                else:
                    val = f"{row[f.name]:g}{(' ' + f.unit) if f.unit else ''}"
                contribs.append({
                    "feature": f.name,
                    "label": f.label,
                    "value": str(val),
                    "impact": round(delta, 4),
                })
        contribs.sort(key=lambda c: c["impact"], reverse=True)
        return contribs[:top]

    def predict(self, row: dict) -> dict:
        prob = float(self._proba(pd.DataFrame([row]))[0])
        level = band_for(prob)
        at_risk = prob >= self.threshold
        return {
            "condition": self.key,
            "title": self.cfg.title,
            "probability": round(prob, 4),
            "at_risk": bool(at_risk),
            "risk_level": level,
            "threshold": self.threshold,
            "model_name": self.model_name,
            "model_version": self.version,
            "contributing_factors": self.contributing_factors(row, prob),
            "recommendation": recommend(self.cfg.title, level, at_risk),
        }


def recommend(title: str, level: str, at_risk: bool) -> str:
    if level == "high":
        return (f"High {title.lower()} risk. Prioritise a clinical review and "
                "confirmatory testing; discuss immediate lifestyle and, if indicated, "
                "pharmacological management with the patient.")
    if level == "moderate":
        return (f"Moderate {title.lower()} risk. Arrange follow-up testing, reinforce "
                "diet and activity guidance, and schedule a review within a few weeks.")
    return (f"Low {title.lower()} risk. Continue routine screening and general "
            "preventive advice; no urgent action indicated by this assessment.")


class Registry:
    """Lazy-loads and caches one model per condition."""

    def __init__(self):
        self._models: dict[str, ConditionModel] = {}

    def get(self, key: str) -> ConditionModel:
        if key not in self._models:
            self._models[key] = ConditionModel(key)
        return self._models[key]

    def all(self) -> dict[str, ConditionModel]:
        for key in CONDITIONS:
            self.get(key)
        return self._models
