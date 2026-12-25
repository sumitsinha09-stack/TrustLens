# TrustLens

Multi-modal scam, phishing, and smishing detection system built with **Python (FastAPI + scikit-learn)** and **Flutter** (Web, Android, iOS).

## Architecture

- **Backend (`backend/`)** — Modular ML pipelines (`text/`, plus planned `image/`, `audio/`, `video/`) served via FastAPI REST APIs.
- **Frontend (`frontend/` — planned)** — Cross-platform Flutter UI for both website and mobile app.

## Project Progress

- [x] **Phase 1: Text Threat Detection Engine (`backend/ml/text/`)**
  - Reusable threat-signal extractor (`features.py`) for URLs, shortened links, IP URLs, emails, phones, currency, and urgency wording.
  - Data preprocessing pipeline (`prepare_data.py`) — deduplicates SMS, IMC'25 smishing, and spam/phishing email corpora.
  - Trained & evaluated models (`train.py`) with metrics saved to `backend/models/text/metrics.json`:
    - **SMS / Smishing** (`ham` / `spam` / `smishing`): Accuracy `97.05%`, Macro-F1 `0.9002`, Binary Threat F1 `0.9712`
    - **Scam Type** (8 classes, IMC'25): Accuracy `85.31%`, Macro-F1 `0.8224`
    - **Lure Principles** (multi-label, IMC'25): Micro-F1 `0.8156`, Macro-F1 `0.6151`
    - **Email** (`phishing` vs `spam`*): Accuracy `99.46%`, Macro-F1 `0.9856`
  - Inference wrapper (`predict.py`) ready for FastAPI.
- [ ] **Phase 2:** FastAPI backend + scan history database
- [ ] **Phase 3:** Responsive Flutter website & mobile app
- [ ] **Phase 4:** Image, audio, and video detection modules

\* *Legitimate `ham` email dataset can be added later; re-running `train.py` automatically enables `ham` / `spam` / `phishing` classification.*

## Setup

```bash
python3.14 -m venv backend/.venv
backend/.venv/bin/pip install -r backend/requirements.txt
```

## Phase 1 Usage (Text Pipeline)

Place raw datasets inside `image datasets/`, then run:

```bash
backend/.venv/bin/python backend/ml/text/prepare_data.py
backend/.venv/bin/python backend/ml/text/train.py
backend/.venv/bin/python backend/ml/text/predict.py
```

Raw datasets (`image datasets/`), processed CSVs (`backend/data/`), and trained `.joblib` binaries are excluded via `.gitignore`.
