# Phase 2 — Model Comparison Results

Model version `1.0.0`. Metrics on the 20% held-out test set (recall bolded — the safety-critical metric). Targets: accuracy ≥ 0.85, recall ≥ 0.85.

## Diabetes  (train=614, test=154)

| Model | Thr | Accuracy | Precision | Recall | F1 | ROC-AUC | Confusion (test) |
|---|---|---|---|---|---|---|---|
| logistic_regression | 0.32 | 0.682 | 0.529 | **0.852** | 0.652 | 0.8076 | tn59/fp41/fn8/tp46 |
| random_forest | 0.29 | 0.701 | 0.548 | **0.852** | 0.667 | 0.8206 | tn62/fp38/fn8/tp46 |
| svm | 0.26 | 0.688 | 0.533 | **0.889** | 0.667 | 0.8096 | tn58/fp42/fn6/tp48 |
| neural_network | 0.40 | 0.662 | 0.511 | **0.870** | 0.644 | 0.7778 | tn55/fp45/fn7/tp47 |
| gradient_boosting | 0.18 | 0.701 | 0.548 | **0.852** | 0.667 | 0.8052 | tn62/fp38/fn8/tp46 |
| stacking_ensemble | 0.18 | 0.688 | 0.534 | **0.870** | 0.662 | 0.825 | tn59/fp41/fn7/tp47 |

**Selected: `random_forest`** (threshold 0.29) — highest accuracy among models meeting the recall target; recall is the safety-critical metric so it is protected first.

## Heart Disease  (train=242, test=61)

| Model | Thr | Accuracy | Precision | Recall | F1 | ROC-AUC | Confusion (test) |
|---|---|---|---|---|---|---|---|
| logistic_regression | 0.42 | 0.885 | 0.818 | **0.964** | 0.885 | 0.9621 | tn27/fp6/fn1/tp27 |
| random_forest | 0.34 | 0.836 | 0.737 | **1.000** | 0.849 | 0.9578 | tn23/fp10/fn0/tp28 |
| svm | 0.32 | 0.803 | 0.700 | **1.000** | 0.824 | 0.9686 | tn21/fp12/fn0/tp28 |
| neural_network | 0.39 | 0.672 | 0.583 | **1.000** | 0.737 | 0.9102 | tn13/fp20/fn0/tp28 |
| gradient_boosting | 0.23 | 0.853 | 0.771 | **0.964** | 0.857 | 0.9589 | tn25/fp8/fn1/tp27 |
| stacking_ensemble | 0.26 | 0.820 | 0.718 | **1.000** | 0.836 | 0.9621 | tn22/fp11/fn0/tp28 |

**Selected: `logistic_regression`** (threshold 0.42) — highest accuracy among models meeting the recall target; recall is the safety-critical metric so it is protected first.
