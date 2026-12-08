"""Phase 6 — end-to-end verification.

Confirms the app's prediction path (the HTTP API) agrees with the in-process Python
model for the same inputs, on known high-risk and low-risk patients. This is the
"the app and the model agree" acceptance check.

Requires the API running on localhost:8000. Run:
    python -m uvicorn main:app --port 8000   (from api/)
    python ml/verify_e2e.py
"""
from __future__ import annotations

import sys
from pathlib import Path

import requests

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "api"))

from predictor import Registry  # noqa: E402

API = "http://localhost:8000"

CASES = {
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

TOL = 1e-6


def login() -> str:
    r = requests.post(f"{API}/auth/login",
                      json={"username": "dr.moyo", "password": "practitioner123"},
                      timeout=10)
    r.raise_for_status()
    return r.json()["token"]


def main() -> int:
    try:
        token = login()
    except Exception as e:
        print(f"FAIL: cannot reach API at {API} ({e}). Start it first.")
        return 2

    registry = Registry()
    headers = {"Authorization": f"Bearer {token}"}
    all_ok = True

    print(f"{'case':22s} {'py_prob':>8s} {'api_prob':>8s} {'match':>6s} "
          f"{'level':>9s} {'expect':>7s}")
    for cond, cases in CASES.items():
        for label, inputs in cases.items():
            py = registry.get(cond).predict(inputs)
            r = requests.post(f"{API}/predict",
                              json={"condition": cond, "inputs": inputs,
                                    "persist": False},
                              headers=headers, timeout=10)
            api = r.json()
            match = abs(py["probability"] - api["probability"]) < TOL
            # High-risk must land moderate/high; low-risk must land low.
            expect_ok = (api["risk_level"] in ("moderate", "high")) if label == "high" \
                else (api["risk_level"] == "low")
            ok = match and expect_ok
            all_ok = all_ok and ok
            print(f"{cond+'/'+label:22s} {py['probability']:8.4f} "
                  f"{api['probability']:8.4f} {'yes' if match else 'NO':>6s} "
                  f"{api['risk_level']:>9s} {'ok' if expect_ok else 'BAD':>7s}")

    print()
    if all_ok:
        print("PASS: app (API) and Python model agree on every case, and "
              "high/low-risk patients are classified as expected.")
        return 0
    print("FAIL: mismatch detected — see rows above.")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
