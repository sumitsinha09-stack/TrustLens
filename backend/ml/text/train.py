"""Train and evaluate Phase 1 modular text threat-detection models.

Models saved to <project>/backend/models/text/:
  1. sms_classifier.joblib       - 3-class: ham / spam / smishing
  2. scam_type_classifier.joblib - multi-class scam category (IMC'25)
  3. email_classifier.joblib     - phishing vs spam (auto-adds ham once present)
  4. lure_classifier.joblib      - multi-label lure principle detector (IMC'25)
  5. metrics.json                - full evaluation report for viva & API metadata
"""

from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
from sklearn.calibration import CalibratedClassifierCV
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
)
from sklearn.model_selection import train_test_split
from sklearn.multiclass import OneVsRestClassifier
from sklearn.pipeline import FeatureUnion, Pipeline
from sklearn.preprocessing import MultiLabelBinarizer
from sklearn.svm import LinearSVC

PROJECT_ROOT = Path(__file__).resolve().parents[3]
DATA_DIR = PROJECT_ROOT / "backend" / "data" / "text"
MODELS_DIR = PROJECT_ROOT / "backend" / "models" / "text"

if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))


def _make_tfidf(max_word_features: int = 25000, max_char_features: int = 30000) -> FeatureUnion:
    return FeatureUnion(
        [
            (
                "word",
                TfidfVectorizer(
                    ngram_range=(1, 2),
                    min_df=2,
                    max_features=max_word_features,
                    sublinear_tf=True,
                ),
            ),
            (
                "char",
                TfidfVectorizer(
                    analyzer="char_wb",
                    ngram_range=(3, 5),
                    min_df=3,
                    max_features=max_char_features,
                    sublinear_tf=True,
                ),
            ),
        ]
    )


def _train_and_pick_best(
    X_train: pd.Series,
    y_train: pd.Series,
    X_test: pd.Series,
    y_test: pd.Series,
    labels: list[str],
    max_word: int = 25000,
    max_char: int = 30000,
) -> tuple[Pipeline, str, dict]:
    """Compare LogisticRegression vs Calibrated LinearSVC and pick highest macro-F1."""
    candidates = {
        "logistic_regression": LogisticRegression(
            max_iter=1500, class_weight="balanced", C=2.0
        ),
        "calibrated_linear_svc": CalibratedClassifierCV(
            LinearSVC(class_weight="balanced", C=0.8), cv=3
        ),
    }

    best_name = ""
    best_pipe: Pipeline | None = None
    best_f1 = -1.0
    comparison: dict[str, dict] = {}

    for name, clf in candidates.items():
        pipe = Pipeline([("tfidf", _make_tfidf(max_word, max_char)), ("clf", clf)])
        pipe.fit(X_train, y_train)
        preds = pipe.predict(X_test)
        acc = float(accuracy_score(y_test, preds))
        f1_macro = float(f1_score(y_test, preds, average="macro", zero_division=0))
        f1_weighted = float(f1_score(y_test, preds, average="weighted", zero_division=0))
        comparison[name] = {
            "accuracy": round(acc, 4),
            "f1_macro": round(f1_macro, 4),
            "f1_weighted": round(f1_weighted, 4),
        }
        if f1_macro > best_f1:
            best_f1 = f1_macro
            best_name = name
            best_pipe = pipe

    assert best_pipe is not None
    y_pred = best_pipe.predict(X_test)
    report = classification_report(y_test, y_pred, labels=labels, output_dict=True, zero_division=0)
    cm = confusion_matrix(y_test, y_pred, labels=labels).tolist()

    metrics = {
        "selected_model": best_name,
        "comparison": comparison,
        "labels": labels,
        "accuracy": round(float(accuracy_score(y_test, y_pred)), 4),
        "precision_macro": round(float(precision_score(y_test, y_pred, average="macro", zero_division=0)), 4),
        "recall_macro": round(float(recall_score(y_test, y_pred, average="macro", zero_division=0)), 4),
        "f1_macro": round(float(f1_score(y_test, y_pred, average="macro", zero_division=0)), 4),
        "f1_weighted": round(float(f1_score(y_test, y_pred, average="weighted", zero_division=0)), 4),
        "classification_report": report,
        "confusion_matrix": cm,
        "train_size": int(len(X_train)),
        "test_size": int(len(X_test)),
    }
    return best_pipe, best_name, metrics


def train_sms_model() -> dict:
    print("\n[1/4] Training SMS / Smishing classifier (ham vs spam vs smishing)...")
    df = pd.read_csv(DATA_DIR / "sms_clean.csv").dropna(subset=["text", "label"])
    X = df["text"].astype(str)
    y = df["label"].astype(str)

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )
    labels = ["ham", "spam", "smishing"]
    pipe, name, metrics = _train_and_pick_best(X_train, y_train, X_test, y_test, labels)

    # Also compute binary (ham vs threat) performance
    y_test_bin = np.where(y_test == "ham", "ham", "threat")
    y_pred_bin = np.where(pipe.predict(X_test) == "ham", "ham", "threat")
    metrics["binary_safe_vs_threat"] = {
        "accuracy": round(float(accuracy_score(y_test_bin, y_pred_bin)), 4),
        "precision_threat": round(float(precision_score(y_test_bin, y_pred_bin, pos_label="threat")), 4),
        "recall_threat": round(float(recall_score(y_test_bin, y_pred_bin, pos_label="threat")), 4),
        "f1_threat": round(float(f1_score(y_test_bin, y_pred_bin, pos_label="threat")), 4),
    }

    out = MODELS_DIR / "sms_classifier.joblib"
    joblib.dump(pipe, out)
    print(
        f"    Saved {name} -> {out.name} | acc={metrics['accuracy']} "
        f"macro_F1={metrics['f1_macro']} | binary_threat_F1={metrics['binary_safe_vs_threat']['f1_threat']}"
    )
    return metrics


def train_scam_type_model() -> dict:
    print("\n[2/4] Training Scam-Type classifier (IMC'25)...")
    df = pd.read_csv(DATA_DIR / "scam_types_clean.csv").dropna(subset=["text", "scam_type"])
    X = df["text"].astype(str)
    y = df["scam_type"].astype(str)
    labels = sorted(y.unique().tolist())

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )
    pipe, name, metrics = _train_and_pick_best(X_train, y_train, X_test, y_test, labels)

    out = MODELS_DIR / "scam_type_classifier.joblib"
    joblib.dump(pipe, out)
    print(f"    Saved {name} -> {out.name} | acc={metrics['accuracy']} macro_F1={metrics['f1_macro']}")
    return metrics


def train_lure_model() -> dict:
    print("\n[3/4] Training multi-label Lure Principles classifier (IMC'25)...")
    df = pd.read_csv(DATA_DIR / "scam_types_clean.csv").dropna(subset=["text", "lure_principles"])
    df = df[df["lure_principles"].astype(str).str.strip() != ""]

    label_lists = [
        [p.strip() for p in str(v).split(",") if p.strip()]
        for v in df["lure_principles"]
    ]
    valid_idx = [i for i, lst in enumerate(label_lists) if lst]
    X = df["text"].iloc[valid_idx].astype(str).reset_index(drop=True)
    y_lists = [label_lists[i] for i in valid_idx]

    mlb = MultiLabelBinarizer()
    Y = mlb.fit_transform(y_lists)

    X_train, X_test, Y_train, Y_test = train_test_split(
        X, Y, test_size=0.2, random_state=42
    )
    pipe = Pipeline(
        [
            ("tfidf", _make_tfidf(max_word_features=20000, max_char_features=20000)),
            ("clf", OneVsRestClassifier(LogisticRegression(max_iter=1000, class_weight="balanced"))),
        ]
    )
    pipe.fit(X_train, Y_train)
    Y_pred = pipe.predict(X_test)

    metrics = {
        "labels": mlb.classes_.tolist(),
        "f1_micro": round(float(f1_score(Y_test, Y_pred, average="micro", zero_division=0)), 4),
        "f1_macro": round(float(f1_score(Y_test, Y_pred, average="macro", zero_division=0)), 4),
        "train_size": int(len(X_train)),
        "test_size": int(len(X_test)),
    }
    out = MODELS_DIR / "lure_classifier.joblib"
    joblib.dump({"pipeline": pipe, "classes": mlb.classes_.tolist()}, out)
    print(f"    Saved {out.name} | micro_F1={metrics['f1_micro']} macro_F1={metrics['f1_macro']}")
    return metrics


def train_email_model() -> dict:
    print("\n[4/4] Training Email classifier...")
    df = pd.read_csv(DATA_DIR / "email_clean.csv").fillna("")
    df["combined"] = (df["subject"].astype(str) + " \n " + df["body"].astype(str)).str.strip()
    df = df[df["combined"].str.len() >= 15]

    labels = sorted(df["label"].astype(str).unique().tolist())
    supports_ham = "ham" in labels
    if not supports_ham:
        print("    Note: email_clean.csv has no 'ham' emails yet -> training 'phishing' vs 'spam'.")
        print("          Once legitimate ham emails are added, re-running train.py adds 'ham' automatically.")

    X = df["combined"]
    y = df["label"].astype(str)

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )
    # Use word-level TF-IDF + smaller char TF-IDF for speed on large email bodies
    pipe, name, metrics = _train_and_pick_best(
        X_train, y_train, X_test, y_test, labels, max_word=30000, max_char=20000
    )
    metrics["supports_ham"] = supports_ham
    metrics["note"] = (
        "Includes legitimate ham emails."
        if supports_ham
        else "Trained on phishing vs spam only (no ham email dataset yet)."
    )

    out = MODELS_DIR / "email_classifier.joblib"
    joblib.dump(pipe, out)
    print(f"    Saved {name} -> {out.name} | acc={metrics['accuracy']} macro_F1={metrics['f1_macro']}")
    return metrics


def main() -> None:
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    results = {
        "trained_at": datetime.now(timezone.utc).isoformat(),
        "models": {
            "sms": train_sms_model(),
            "scam_type": train_scam_type_model(),
            "lure_principles": train_lure_model(),
            "email": train_email_model(),
        },
    }
    metrics_path = MODELS_DIR / "metrics.json"
    metrics_path.write_text(json.dumps(results, indent=2), encoding="utf-8")
    print(f"\nAll models trained! Metrics saved to {metrics_path.relative_to(PROJECT_ROOT)}")


if __name__ == "__main__":
    main()
