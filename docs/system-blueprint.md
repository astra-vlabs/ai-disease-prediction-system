# System Blueprint — AI-Based Disease Prediction System

**Project:** AI-Based Disease Prediction System for Early Detection of Chronic Illnesses in Zimbabwean Healthcare Settings
**Pilot scope:** Diabetes and Heart Disease screening
**Document type:** Design blueprint (non-code specification)
**Status:** Prototype design reference

---

## 1. Purpose

The system is a decision-support tool for healthcare practitioners. It analyses a patient's symptoms, lifestyle information and medical history, estimates the likelihood that the patient is at risk of a chronic illness, and returns a clear, actionable risk report. It is not a diagnostic authority; it flags at-risk individuals earlier than routine check-ups would, so that a clinician can intervene sooner.

The design assumes a resource-constrained environment: modest hardware, intermittent connectivity, and users who are clinical staff rather than data scientists. Every architectural choice below is weighed against affordability, offline tolerance and ease of use.

---

## 2. Objectives

The system is built to satisfy four concrete objectives:

1. **Data capture interface** — provide a user interface and dashboard through which a practitioner can enter patient symptoms, lifestyle data and medical history quickly and without error.
2. **Secure storage** — persist patient records, predictions and user accounts in a secure, structured database with controlled access.
3. **Predictive model** — train and serve a machine-learning model that estimates the risk of diabetes and heart disease from the captured data.
4. **Automated reporting** — generate a plain-language risk report (risk level, contributing factors, recommendation) automatically after each assessment.

A design decision only earns its place if it advances one of these four objectives.

---

## 3. Scope

**In scope**
- Two conditions in the pilot: diabetes and heart disease.
- Structured, practitioner-entered data (numeric and categorical fields).
- Risk estimation, not confirmed diagnosis.
- Single-facility deployment with a small number of practitioner and administrator accounts.

**Out of scope (this phase)**
- Unstructured data (free-text clinical notes, medical images).
- Direct patient self-service access.
- Integration with national hospital information systems (designed for, but not delivered).
- Conditions beyond the two pilot diseases.

Anything out of scope is deliberately deferred, not forgotten — Section 12 lists the intended growth path.

---

## 4. User Roles

| Role | What they can do | What they cannot do |
|------|------------------|---------------------|
| **Healthcare Practitioner** | Log in; create a new assessment; enter patient data; run a prediction; view and reopen risk reports; view a patient's history | Manage user accounts; change system configuration; view audit logs |
| **System Administrator** | Create and deactivate user accounts; assign roles; review system and access logs; manage reference/configuration data | Not expected to perform clinical assessments (though not blocked from it) |

Two roles are enough for the pilot. Role separation exists mainly to protect account management and audit functions from ordinary clinical users.

---

## 5. Functional Features

The system is organised into five functional modules. Each is described by *what it must do*, not how it is coded.

### 5.1 Authentication & Access Control
- Every user authenticates before reaching any patient data.
- Sessions expire after a period of inactivity; users are prompted to log out at the end of each session.
- Access is role-scoped: the interface only exposes the actions a role is permitted to perform.

### 5.2 Patient Data Capture
- A structured assessment form collects the fields the model needs (e.g. age, sex, relevant vitals, lifestyle indicators, family history, presenting symptoms).
- Input is validated at the point of entry: ranges are enforced, required fields are checked, and obviously invalid values are rejected before submission.
- Partially complete assessments can be saved and resumed, so a consultation is not lost to a dropped connection.

### 5.3 Risk Prediction
- On submission, the captured data is passed to the trained model, which returns a risk score for each pilot condition.
- The score is translated into a banded **risk level** (e.g. low / moderate / high) so that clinicians read a category, not a raw probability.
- The main contributing factors behind the score are surfaced, so the output is interpretable rather than a black box.

### 5.4 Automated Risk Reporting
- A report is generated automatically for each assessment: patient reference, date, risk level per condition, key contributing factors, and a short plain-language recommendation.
- Reports are stored against the patient record and can be reopened later.
- The wording is designed to be understood by a practitioner in seconds during a live consultation.

### 5.5 Records & History
- Each patient has a persistent record linking all their assessments, predictions and reports over time.
- Practitioners can review a patient's history to see how risk has changed across visits.

### 5.6 Administration
- Account lifecycle management (create, assign role, deactivate).
- Review of access and system logs for accountability.
- Management of reference data used by the forms and the model.

---

## 6. Architecture

The system follows a **layered architecture** with four horizontal layers and one cross-cutting security concern. Separation keeps the model independent of the interface and allows any layer to change without disturbing the others.

```
┌─────────────────────────────────────────────────────────────┐
│  PRESENTATION LAYER                                          │
│  • Practitioner web dashboard (desktop-first)               │
│  • Mobile client (for lower-connectivity / on-the-move use) │
│  • Assessment forms, risk reports, patient history views    │
└───────────────────────────┬─────────────────────────────────┘
                            │  REST / JSON over HTTPS
┌───────────────────────────┴─────────────────────────────────┐
│  APPLICATION LAYER (API + business logic)                   │
│  • API gateway: single mediating entry point                │
│  • Authentication, session and role enforcement             │
│  • Assessment orchestration, validation, report generation  │
│  • Serialises requests to the ML layer, formats responses   │
└───────────────────────────┬─────────────────────────────────┘
                            │  in-process / service call
┌───────────────────────────┴─────────────────────────────────┐
│  MACHINE LEARNING LAYER                                      │
│  • Serialised, pre-trained prediction model                 │
│  • Pre-processing pipeline (imputation, encoding, scaling)  │
│  • Risk scoring + contributing-factor extraction            │
│  • Retraining pipeline (offline, periodic)                  │
└───────────────────────────┬─────────────────────────────────┘
                            │  queries
┌───────────────────────────┴─────────────────────────────────┐
│  DATA LAYER                                                  │
│  • Relational database: patients, records, predictions,     │
│    recommendations, user accounts                           │
│  • Model artefact store (serialised model + version)        │
└─────────────────────────────────────────────────────────────┘

  SECURITY  ── spans all layers: transport encryption, access
              control, input validation, audit logging,
              data-at-rest protection
```

### 6.1 Presentation Layer
A web dashboard is the primary interface for in-facility use; a mobile client supports practitioners working away from a desk or on weaker connections. Both are thin: they render forms and reports and hold no business logic of their own. They communicate with the backend only through the API.

### 6.2 Application Layer
All logic funnels through a single **API gateway**, which mediates between the frontend, the prediction engine and the database. This layer owns authentication, role enforcement, input validation, assessment orchestration and report generation. Because everything passes through one boundary, a change inside one module (for example, retraining the model) does not ripple out to the clients.

### 6.3 Machine Learning Layer
The model is trained offline and loaded as a serialised artefact for fast inference. A fixed pre-processing pipeline — imputation of missing values, encoding of categorical fields, scaling — is applied identically at training and prediction time, so the model always sees data in the same shape. The layer returns both a score and the factors that most influenced it. Retraining is a separate, periodic, offline process; the live system simply swaps in a new versioned artefact.

### 6.4 Data Layer
A relational database holds all persistent state. The model artefact and its version are stored alongside, so the system always knows which model produced a given prediction.

### 6.5 Security (cross-cutting)
Security is not a layer but a concern that touches all of them: encrypted transport between client and server, role-based access control at the application boundary, validation at every entry point, protection of data at rest, and an audit trail of access and administrative actions.

---

## 7. Data Model

The core entities and their relationships:

- **Patient** — a person being screened.
- **Practitioner** — a clinical user who conducts assessments.
- **Medical Record** — a captured assessment for a patient. *(A patient has many medical records.)*
- **Prediction** — a risk result produced from a medical record. *(A record produces one or more predictions — one per condition.)*
- **Recommendation** — the plain-language guidance attached to a prediction. *(Each prediction yields a recommendation.)*
- **User Account** — the login and role for a practitioner or administrator. *(A practitioner owns the account through which the system is accessed.)*

```
PATIENT ──< MEDICAL_RECORD ──< PREDICTION ──── RECOMMENDATION

PRACTITIONER ──── USER_ACCOUNT
```

Key principle: a prediction is always traceable back to the exact record it came from and the model version that produced it. Nothing is a floating result.

---

## 8. Machine Learning Design

**Task.** Binary risk classification per condition (at-risk / not at-risk), reported as a banded risk level.

**Model choice.** An ensemble method (random forest) is the reference model. It was selected because, on the benchmark datasets, it gave the highest accuracy on both conditions while remaining interpretable enough to expose contributing factors. Logistic regression, a support vector machine and a small neural network are the comparison baselines.

**Data.** The pilot trains on established public datasets for diabetes and heart disease. The database is deliberately designed so that locally collected, anonymised records can later be folded into retraining, gradually adapting the model to the Zimbabwean patient population.

**Pipeline (conceptual).**
1. Ingest and clean data (impute missing values, standardise formats).
2. Encode categorical fields; scale numeric fields.
3. Address class imbalance (resampling and/or class weighting) so the model stays sensitive to genuinely at-risk cases.
4. Train and evaluate with cross-validation.
5. Select the best model; serialise it with a version tag.
6. Serve for inference; retrain periodically as new data accumulates.

**Evaluation.** Accuracy, precision, recall and the confusion matrix — with particular attention to **false negatives**, since a missed at-risk patient is the most costly error in this setting.

---

## 9. Non-Functional Requirements

| Attribute | Target / intent |
|-----------|-----------------|
| **Performance** | A prediction returns within roughly a second, so it fits inside a live consultation. |
| **Usability** | Clinical staff can complete an assessment with minimal training; outputs are read as categories, not raw numbers. |
| **Reliability** | Data is stored and retrieved without loss; partially entered assessments survive a dropped connection. |
| **Offline tolerance** | Designed to degrade gracefully on intermittent connectivity; mobile client supports lower-bandwidth use. |
| **Affordability** | Built on open-source components and modest hardware; no per-seat licensing. |
| **Maintainability** | Layered separation means the model, API and interface evolve independently. |
| **Scalability** | Can extend to more conditions and more facilities without redesign. |
| **Security & privacy** | Access control, encryption in transit and at rest, audit logging; patient data handled on a need-to-know basis. |

---

## 10. Security & Privacy Principles

- **Least privilege** — users see and do only what their role requires.
- **Encryption** — data protected in transit and at rest.
- **Validation everywhere** — no input trusted without checking.
- **Auditability** — access and administrative actions are logged.
- **Anonymisation** — any locally collected data used for retraining is anonymised.
- **Human-in-the-loop** — the system advises; the clinician decides. No automated clinical action is taken on a patient without a practitioner.

---

## 11. Deployment Environment (reference)

A modest setup suited to a typical facility:

- Development/deployment host: mid-range machine (Intel Core i5-class, 8 GB RAM minimum, 16 GB recommended for model training, 256 GB SSD).
- Operating system: Windows 10/11 or Ubuntu Linux 20.04+.
- Local server or lightweight cloud hosting for the backend and database.
- All core software open-source, keeping recurring cost near zero.

---

## 12. Future Extensions

The blueprint intentionally leaves room to grow:

- **More conditions** — extend beyond diabetes and heart disease to, for example, hypertension and chronic kidney disease.
- **Unstructured data** — incorporate clinical notes and medical images through deep learning.
- **HIS integration** — connect to existing hospital information systems to remove duplicate data entry.
- **Local retraining loop** — operationalise retraining on anonymised local records to improve local relevance.
- **Bias monitoring** — add methods to detect and reduce bias in predictions as the model adapts.
- **Rural/offline deployment** — strengthen offline-capable and mobile operation for low-connectivity settings.

---

## 13. Design Principles (summary)

1. **Support, don't replace, the clinician.** The system flags risk; a human makes the call.
2. **Interpretability over opacity.** Every score comes with the factors behind it.
3. **Separation of concerns.** Interface, logic, model and data evolve independently.
4. **Traceability.** Every prediction ties back to its record and its model version.
5. **Built for the context.** Affordable, offline-tolerant, and usable by non-specialists.
6. **Safety-first evaluation.** Minimise missed at-risk patients above all other errors.

---

*This document describes the intended shape of the system. It is a design reference, not an implementation. Code, schemas and configuration live separately and should conform to the structure and principles set out here.*
