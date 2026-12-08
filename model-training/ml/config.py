"""Single source of truth for each condition: features, types, and input ranges.

Training, the test harness and the FastAPI service all import from here so the
model never sees data in a different shape than it was trained on.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
MODELS_DIR = ROOT / "ml" / "models"
MODELS_DIR.mkdir(parents=True, exist_ok=True)

MODEL_VERSION = "1.0.0"


@dataclass(frozen=True)
class Field:
    name: str
    label: str
    kind: str            # "numeric" | "categorical"
    min: float | None = None
    max: float | None = None
    unit: str = ""
    options: dict | None = None   # for categorical: {value: human label}
    help: str = ""


@dataclass(frozen=True)
class ConditionConfig:
    key: str
    title: str
    csv: str
    target: str
    fields: list[Field]
    zero_as_missing: list[str] = field(default_factory=list)

    @property
    def numeric(self) -> list[str]:
        return [f.name for f in self.fields if f.kind == "numeric"]

    @property
    def categorical(self) -> list[str]:
        return [f.name for f in self.fields if f.kind == "categorical"]

    @property
    def feature_names(self) -> list[str]:
        return [f.name for f in self.fields]


DIABETES = ConditionConfig(
    key="diabetes",
    title="Diabetes",
    csv="diabetes.csv",
    target="Outcome",
    zero_as_missing=["Glucose", "BloodPressure", "SkinThickness", "Insulin", "BMI"],
    fields=[
        Field("Pregnancies", "Pregnancies", "numeric", 0, 20, "", help="Number of times pregnant"),
        Field("Glucose", "Glucose", "numeric", 40, 300, "mg/dL", help="Plasma glucose (2h OGTT)"),
        Field("BloodPressure", "Blood pressure", "numeric", 30, 200, "mm Hg", help="Diastolic"),
        Field("SkinThickness", "Skin thickness", "numeric", 0, 100, "mm", help="Triceps skin fold"),
        Field("Insulin", "Insulin", "numeric", 0, 900, "mu U/mL", help="2-hour serum insulin"),
        Field("BMI", "BMI", "numeric", 10, 70, "kg/m²", help="Body mass index"),
        Field("DiabetesPedigreeFunction", "Pedigree function", "numeric", 0.05, 2.5, "",
              help="Genetic diabetes risk score"),
        Field("Age", "Age", "numeric", 18, 100, "years"),
    ],
)

HEART = ConditionConfig(
    key="heart",
    title="Heart Disease",
    csv="heart.csv",
    target="target",
    zero_as_missing=[],
    fields=[
        Field("age", "Age", "numeric", 18, 100, "years"),
        Field("sex", "Sex", "categorical", options={0: "Female", 1: "Male"}),
        Field("cp", "Chest pain type", "categorical",
              options={0: "Typical angina", 1: "Atypical angina", 2: "Non-anginal", 3: "Asymptomatic"}),
        Field("trestbps", "Resting BP", "numeric", 80, 220, "mm Hg"),
        Field("chol", "Cholesterol", "numeric", 100, 600, "mg/dL"),
        Field("fbs", "Fasting blood sugar >120", "categorical", options={0: "No", 1: "Yes"}),
        Field("restecg", "Resting ECG", "categorical",
              options={0: "Normal", 1: "ST-T abnormality", 2: "LV hypertrophy"}),
        Field("thalach", "Max heart rate", "numeric", 60, 220, "bpm"),
        Field("exang", "Exercise angina", "categorical", options={0: "No", 1: "Yes"}),
        Field("oldpeak", "ST depression", "numeric", 0, 7, "", help="Oldpeak"),
        Field("slope", "ST slope", "categorical",
              options={0: "Upsloping", 1: "Flat", 2: "Downsloping"}),
        Field("ca", "Major vessels", "categorical", options={0: "0", 1: "1", 2: "2", 3: "3"}),
        Field("thal", "Thalassemia", "categorical",
              options={1: "Normal", 2: "Fixed defect", 3: "Reversible defect"}),
    ],
)

CONDITIONS = {c.key: c for c in (DIABETES, HEART)}

# Risk banding thresholds applied to the model's probability output.
RISK_BANDS = [
    (0.34, "low"),
    (0.67, "moderate"),
    (1.01, "high"),
]


def band_for(prob: float) -> str:
    for upper, label in RISK_BANDS:
        if prob < upper:
            return label
    return "high"
