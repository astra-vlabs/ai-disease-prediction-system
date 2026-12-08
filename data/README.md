# Datasets

Two established public datasets back the pilot's two conditions. Both are loaded,
described and validated here. The exact same preprocessing pipeline
(`ml/preprocess.py`) is applied at training and prediction time.

## Diabetes — Pima Indians Diabetes

Origin: Pima Indians Diabetes (public mirror). All patients are females of Pima Indian
heritage, aged 21+. The dataset's well-known quirk is that several columns use
**0 to encode a missing measurement** (a glucose or BMI of 0 is impossible); the
pipeline imputes these.

- **Rows:** 768
- **Features:** 8  |  **Target:** `Outcome`
- **Class balance:** at-risk=268 (34.9%), not-at-risk=500 (65.1%)
- **Explicit missing (NaN) cells:** 0
- **Zeros treated as missing** (physiologically impossible): `Glucose`=5, `BloodPressure`=35, `SkinThickness`=227, `Insulin`=374, `BMI`=11

| Feature | Description | Min | Max | Mean | Missing |
|---|---|---|---|---|---|
| `Pregnancies` | Number of times pregnant | 0 | 17 | 3.85 | 0 |
| `Glucose` | Plasma glucose concentration (2h oral glucose tolerance test) | 0 | 199 | 120.89 | 5 |
| `BloodPressure` | Diastolic blood pressure (mm Hg) | 0 | 122 | 69.11 | 35 |
| `SkinThickness` | Triceps skin fold thickness (mm) | 0 | 99 | 20.54 | 227 |
| `Insulin` | 2-Hour serum insulin (mu U/ml) | 0 | 846 | 79.80 | 374 |
| `BMI` | Body mass index (kg/m^2) | 0 | 67.1 | 31.99 | 11 |
| `DiabetesPedigreeFunction` | Diabetes pedigree function (genetic risk score) | 0.078 | 2.42 | 0.47 | 0 |
| `Age` | Age (years) | 21 | 81 | 33.24 | 0 |
| `Outcome` | TARGET — 1 = diabetes, 0 = no diabetes | 0 | 1 | 0.35 | 0 |

## Heart Disease — UCI Cleveland

Origin: UCI Cleveland Heart Disease. The original target is a 0–4 severity grade;
following standard practice it is collapsed to **binary at-risk (>0) vs not (0)**.

- **Rows:** 303
- **Features:** 13  |  **Target:** `target`
- **Class balance:** at-risk=139 (45.9%), not-at-risk=164 (54.1%)
- **Explicit missing (NaN) cells:** 6

| Feature | Description | Min | Max | Mean | Missing |
|---|---|---|---|---|---|
| `age` | Age (years) | 29 | 77 | 54.44 | 0 |
| `sex` | Sex (1 = male, 0 = female) | 0 | 1 | 0.68 | 0 |
| `cp` | Chest pain type (0-3) | 1 | 4 | 3.16 | 0 |
| `trestbps` | Resting blood pressure (mm Hg) | 94 | 200 | 131.69 | 0 |
| `chol` | Serum cholesterol (mg/dl) | 126 | 564 | 246.69 | 0 |
| `fbs` | Fasting blood sugar > 120 mg/dl (1 true, 0 false) | 0 | 1 | 0.15 | 0 |
| `restecg` | Resting ECG results (0-2) | 0 | 2 | 0.99 | 0 |
| `thalach` | Maximum heart rate achieved | 71 | 202 | 149.61 | 0 |
| `exang` | Exercise-induced angina (1 yes, 0 no) | 0 | 1 | 0.33 | 0 |
| `oldpeak` | ST depression induced by exercise relative to rest | 0 | 6.2 | 1.04 | 0 |
| `slope` | Slope of the peak exercise ST segment (0-2) | 1 | 3 | 1.60 | 0 |
| `ca` | Number of major vessels (0-3) coloured by fluoroscopy | 0 | 3 | 0.67 | 4 |
| `thal` | Thalassemia (1 normal, 2 fixed defect, 3 reversible defect) | 3 | 7 | 4.73 | 2 |
| `target` | TARGET — 1 = heart disease present, 0 = absent | 0 | 1 | 0.46 | 0 |

## Notes on data quality

- Diabetes: `Insulin` and `SkinThickness` have a large share of 0-as-missing
  values; median imputation inside the pipeline handles these without leaking
  test information (fit on train folds only).
- Heart: a handful of `ca`/`thal` cells are missing (`?` in the raw file) and are
  imputed. Categorical fields (`cp`, `restecg`, `slope`, `thal`) are one-hot encoded.
- Both targets are moderately imbalanced toward the not-at-risk class, which is why
  Phase 2 applies class weighting / resampling and evaluates on **recall** first.
