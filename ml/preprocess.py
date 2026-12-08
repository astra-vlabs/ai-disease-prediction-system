"""Reusable preprocessing pipeline. Fitted once during training, serialised with the
model, and re-applied identically at prediction time."""
from __future__ import annotations

import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.impute import SimpleImputer
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import (FunctionTransformer, OneHotEncoder,
                                   StandardScaler)

from config import ConditionConfig


def zeros_to_nan(df: pd.DataFrame, cols: list[str]) -> pd.DataFrame:
    """Replace physiologically-impossible zeros with NaN so they get imputed.

    Pure/stateless — safe to call at train and predict time identically.
    """
    df = df.copy()
    for c in cols:
        if c in df.columns:
            df[c] = df[c].replace(0, np.nan)
    return df


def _engineer(df: pd.DataFrame) -> pd.DataFrame:
    """Derive extra features from the raw inputs. Stateless & deterministic, so it
    behaves identically at train and predict time. Only adds columns it has inputs
    for, keeping the pipeline usable for either condition."""
    df = df.copy()
    cols = set(df.columns)
    if {"Glucose", "BMI"} <= cols:
        df["glucose_bmi"] = df["Glucose"] * df["BMI"] / 1000.0
    if {"Glucose", "Age"} <= cols:
        df["glucose_age"] = df["Glucose"] * df["Age"] / 1000.0
    if {"Insulin", "Glucose"} <= cols:
        df["insulin_glucose"] = df["Insulin"] / (df["Glucose"] + 1.0)
    if "BMI" in cols:
        df["obese"] = (df["BMI"] >= 30).astype(float)
    if "Glucose" in cols:
        df["hyperglycemic"] = (df["Glucose"] >= 140).astype(float)
    if {"age", "thalach"} <= cols:
        # Heart-rate reserve proxy: (220 - age) - achieved max HR
        df["hr_reserve"] = (220 - df["age"]) - df["thalach"]
    if {"oldpeak", "age"} <= cols:
        df["oldpeak_age"] = df["oldpeak"] * df["age"] / 100.0
    return df


def engineered_numeric(cfg: ConditionConfig) -> list[str]:
    """Names of engineered numeric columns produced by _engineer for this condition."""
    sample = pd.DataFrame({f: [0.0] for f in cfg.feature_names})
    extra = [c for c in _engineer(sample).columns if c not in cfg.feature_names]
    return extra


def preprocessor_steps(cfg: ConditionConfig) -> list[tuple]:
    """The preprocessing steps as a flat list of (name, transformer) tuples so they
    can be embedded directly in an imblearn Pipeline (which forbids nested Pipelines
    as intermediate steps). Engineer first (adds columns), then column-transform."""
    numeric_cols = cfg.numeric + engineered_numeric(cfg)
    numeric = Pipeline([
        ("impute", SimpleImputer(strategy="median")),
        ("scale", StandardScaler()),
    ])
    categorical = Pipeline([
        ("impute", SimpleImputer(strategy="most_frequent")),
        ("onehot", OneHotEncoder(handle_unknown="ignore")),
    ])
    ct = ColumnTransformer([
        ("num", numeric, numeric_cols),
        ("cat", categorical, cfg.categorical),
    ])
    return [
        ("engineer", FunctionTransformer(_engineer)),
        ("columns", ct),
    ]


def build_preprocessor(cfg: ConditionConfig) -> Pipeline:
    """Standalone preprocessing pipeline (for inspection / reuse outside imblearn)."""
    return Pipeline(preprocessor_steps(cfg))


def load_frame(cfg: ConditionConfig, csv_path) -> tuple[pd.DataFrame, pd.Series]:
    df = pd.read_csv(csv_path)
    df = zeros_to_nan(df, cfg.zero_as_missing)
    X = df[cfg.feature_names].copy()
    y = df[cfg.target].astype(int)
    return X, y
