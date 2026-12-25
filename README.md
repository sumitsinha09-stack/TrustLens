# TrustLens

Multi-modal scam, phishing, and smishing detection system built with **Python (FastAPI + scikit-learn)** and **Flutter** (Web, Android, iOS).

## Architecture

- **Backend (`backend/`)** — Modular ML pipelines (`text/`, `image/`, plus planned `audio/`, `video/`) served via FastAPI REST APIs.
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
- [x] **Phase 2: Image Tampering Detection Engine (`backend/ml/image/`)**
  - Canonical JPEG + Error Level Analysis (ELA) pipeline (`ela.py`, `prepare_data.py`) on `CASIA2` (`12,418` unique images, `196` duplicates removed, `0` failures).
  - Dual-input 6-channel `ResNet18` (RGB + ELA) trained on Apple Silicon MPS (`train.py`) with metrics saved to `backend/models/image/metrics.json`:
    - **All formats (`n=1,863`):** Accuracy `89.91%`, Macro-F1 `0.8975`, Tampered Recall `94.01%`, ROC-AUC `0.9610`
    - **Strict JPG-only (`n=1,396`, no format bias):** Accuracy `88.83%`, Macro-F1 `0.8561`, Tampered Recall `93.85%`, ROC-AUC `0.9654`
  - Inference wrapper (`predict.py`) + visual ELA heatmap generator (`make_visual_ela_bytes`) ready for FastAPI.
- [x] **Phase 3: FastAPI Backend & Scan History Database (`backend/app/`)**
  - Config & SQLAlchemy DB layer (`config.py`, `database.py`, `models.py`) — SQLite default (`backend/trustlens.db`), PostgreSQL-ready via `DATABASE_URL` in `.env`.
  - Lazy-loading `DetectorRegistry` + unified risk-level & multi-modal `fusion.py` helper.
  - Endpoints:
    - `GET /api/health` & `GET /api/models`
    - `POST /api/scan/sms`, `POST /api/scan/email`, `POST /api/scan/image` *(includes optional ELA heatmap PNG base64!)*
    - `POST /api/scan/audio` & `POST /api/scan/video` *(clean `501` placeholders for Phase 5)*
    - `GET /api/history`, `GET /api/history/{id}`, `DELETE /api/history/{id}`, `GET /api/stats`
  - Verified with `pytest` (`6 passed`).
- [x] **Phase 4: Responsive Flutter Website & Mobile App (`frontend/`)**
  - Friendly companion UI with twilight-purple theme, warm-cream dashed dropzone cards, honey-gold CTAs, circular risk gauge, and 3 custom **LensBot** mascot illustrations (`mascot_detective.jpg`, `mascot_alert.jpg`, `mascot_safe.jpg`).
  - Responsive navigation: top pill bar on Web/Desktop (`Scan`, `My History`, `Insights`, `How to Spot Scams`) and bottom bar + dedicated Verdict page on Mobile.
  - Supports **SMS**, **Email**, and **Image** (with **Original ↔ ELA Heatmap** toggle!) live, plus **Audio** and **Video** coming-soon slots, Quick-Sample demo tags, history filters, live model accuracy cards, and editable backend URL dialog.
  - Verified with `flutter analyze` (0 issues), `flutter test` (passed), and `flutter build web` (`build/web`).
- [ ] **Phase 5:** Audio & video detection modules (+ legitimate `ham` emails)

\* *Legitimate `ham` email dataset can be added later; re-running `train.py` automatically enables `ham` / `spam` / `phishing` classification.*

## Setup

```bash
python3.14 -m venv backend/.venv
backend/.venv/bin/pip install -r backend/requirements.txt
```

## Pipeline Usage

Place raw datasets inside `text datasets/` and `image dataset/`, then run:

```bash
# Phase 1: Text
backend/.venv/bin/python backend/ml/text/prepare_data.py
backend/.venv/bin/python backend/ml/text/train.py
backend/.venv/bin/python backend/ml/text/predict.py

# Phase 2: Image (CASIA2)
backend/.venv/bin/python backend/ml/image/prepare_data.py
backend/.venv/bin/python backend/ml/image/train.py
backend/.venv/bin/python backend/ml/image/predict.py
# Phase 3: Run FastAPI server (Swagger docs at http://localhost:8000/docs)
backend/.venv/bin/uvicorn backend.app.main:app --reload --host 0.0.0.0 --port 8000

# Run API tests
backend/.venv/bin/python -m pytest backend/tests/test_api.py -v

# Phase 4: Run Flutter website / mobile app
cd frontend && flutter run -d chrome
```

Raw datasets (`text datasets/`, `image dataset/`, `datasets/`), processed data (`backend/data/`), and trained model binaries (`*.joblib`, `*.pt`, `*.pth`) are excluded via `.gitignore`.
