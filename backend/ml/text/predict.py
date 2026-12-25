"""Inference helper for the Phase 1 text threat-detection models.

Used both for CLI verification now and directly by FastAPI endpoints in Phase 2.
Accepts raw SMS, email, OCR-extracted image text, or audio/video transcripts.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

import joblib

PROJECT_ROOT = Path(__file__).resolve().parents[3]
MODELS_DIR = PROJECT_ROOT / "backend" / "models" / "text"

if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from backend.ml.text.features import extract_text_signals, normalize_whitespace


class TextThreatDetector:
    """Lazy-loading wrapper around the trained Phase 1 text models."""

    def __init__(self, models_dir: Path = MODELS_DIR) -> None:
        self.models_dir = models_dir
        self.sms_model = joblib.load(models_dir / "sms_classifier.joblib")
        self.scam_type_model = joblib.load(models_dir / "scam_type_classifier.joblib")
        lure_bundle = joblib.load(models_dir / "lure_classifier.joblib")
        self.lure_model = lure_bundle["pipeline"]
        self.lure_classes: list[str] = lure_bundle["classes"]
        self.email_model = joblib.load(models_dir / "email_classifier.joblib")

        metrics_path = models_dir / "metrics.json"
        self.metrics = json.loads(metrics_path.read_text(encoding="utf-8")) if metrics_path.exists() else {}
        self.email_supports_ham = bool(
            self.metrics.get("models", {}).get("email", {}).get("supports_ham", False)
        )

    @staticmethod
    def _probs(model: Any, text: str) -> dict[str, float]:
        classes = [str(c) for c in model.classes_]
        probs = model.predict_proba([text])[0]
        return {cls: round(float(p), 4) for cls, p in zip(classes, probs)}

    def predict_sms(self, text: str) -> dict[str, Any]:
        cleaned = normalize_whitespace(text)
        signals = extract_text_signals(cleaned)
        probs = self._probs(self.sms_model, cleaned)
        verdict = max(probs, key=probs.get)
        threat_score = round(1.0 - probs.get("ham", 0.0), 4)

        scam_type = None
        scam_type_probs = None
        lures: list[str] = []
        if verdict != "ham" or threat_score >= 0.4:
            scam_type_probs = self._probs(self.scam_type_model, cleaned)
            scam_type = max(scam_type_probs, key=scam_type_probs.get)
            lure_pred = self.lure_model.predict([cleaned])[0]
            lures = [cls for cls, flag in zip(self.lure_classes, lure_pred) if flag == 1]

        return {
            "modality": "text_sms",
            "verdict": verdict,
            "risk_level": "high" if threat_score >= 0.7 else "medium" if threat_score >= 0.4 else "low",
            "confidence": probs[verdict],
            "threat_score": threat_score,
            "probabilities": probs,
            "scam_type": scam_type,
            "lure_principles": lures,
            "red_flags": signals["risk_flags"],
            "signals": {
                "urls": signals["urls"],
                "shortened_urls": signals["shortened_urls"],
                "emails": signals["emails"],
                "phones": signals["phones"],
            },
        }

    def predict_email(self, subject: str, body: str) -> dict[str, Any]:
        combined = normalize_whitespace(f"{subject} \n {body}")
        signals = extract_text_signals(combined)
        probs = self._probs(self.email_model, combined)
        verdict = max(probs, key=probs.get)

        result: dict[str, Any] = {
            "modality": "text_email",
            "verdict": verdict,
            "confidence": probs[verdict],
            "probabilities": probs,
            "supports_ham": self.email_supports_ham,
            "red_flags": signals["risk_flags"],
            "signals": {
                "urls": signals["urls"],
                "shortened_urls": signals["shortened_urls"],
                "emails": signals["emails"],
                "phones": signals["phones"],
            },
        }
        if not self.email_supports_ham:
            result["note"] = (
                "Email model currently classifies phishing vs spam only "
                "(add legitimate ham emails to enable safe-vs-threat classification)."
            )
        return result


def _run_demo() -> None:
    detector = TextThreatDetector()
    sms_samples = [
        "Hey, are we still meeting for coffee at 5pm today?",
        "URGENT: Your bank account has been suspended! Verify your KYC immediately at http://bit.ly/3xFakeBank to avoid block.",
        "FREE entry! Win a $1000 gift card now. Text WIN to 87121 to claim your prize!",
        "USPS: Your package is held at customs due to unpaid $1.99 fee. Pay now: http://cutt.ly/pkg123",
    ]
    print("=== SMS / Smishing Predictions ===")
    for s in sms_samples:
        res = detector.predict_sms(s)
        print(f"\nText: {s}")
        print(
            f"  -> verdict={res['verdict']} | risk={res['risk_level']} | "
            f"threat_score={res['threat_score']} | scam_type={res['scam_type']} | "
            f"lures={res['lure_principles']}"
        )
        if res["red_flags"]:
            print(f"  -> red_flags: {res['red_flags']}")

    email_samples = [
        (
            "Action Required: Verify your PayPal account immediately",
            "Dear customer, your PayPal account will be suspended within 24 hours. Click http://192.168.1.10/login to confirm your password and billing details.",
        ),
        (
            "Cheapest meds online - 80% OFF today!",
            "Order discount pharmacy pills with no prescription required. Fast worldwide shipping. Unsubscribe anytime.",
        ),
    ]
    print("\n=== Email Predictions (phishing vs spam) ===")
    for subj, body in email_samples:
        res = detector.predict_email(subj, body)
        print(f"\nSubject: {subj}")
        print(f"  -> verdict={res['verdict']} | confidence={res['confidence']} | probs={res['probabilities']}")


if __name__ == "__main__":
    _run_demo()
