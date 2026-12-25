"""Lazy-loading registry for modular ML detectors.

Adding audio or video later only requires adding a new loader here
without changing existing text or image endpoints.
"""

from __future__ import annotations

import json
import threading
from pathlib import Path
from typing import Any

from backend.app.config import settings
from backend.ml.image.predict import ImageTamperDetector
from backend.ml.text.predict import TextThreatDetector


class DetectorRegistry:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._text: TextThreatDetector | None = None
        self._image: ImageTamperDetector | None = None

    @property
    def text_available(self) -> bool:
        return (settings.text_models_dir / "sms_classifier.joblib").exists()

    @property
    def image_available(self) -> bool:
        return (settings.image_models_dir / "tamper_detector.pt").exists()

    @property
    def availability(self) -> dict[str, bool]:
        return {
            "text_sms": self.text_available,
            "text_email": (settings.text_models_dir / "email_classifier.joblib").exists(),
            "image_tampering": self.image_available,
            "audio": False,
            "video": False,
        }

    def get_text(self) -> TextThreatDetector:
        if self._text is None:
            with self._lock:
                if self._text is None:
                    self._text = TextThreatDetector(models_dir=settings.text_models_dir)
        return self._text

    def get_image(self) -> ImageTamperDetector:
        if self._image is None:
            with self._lock:
                if self._image is None:
                    self._image = ImageTamperDetector(
                        model_path=settings.image_models_dir / "tamper_detector.pt"
                    )
        return self._image

    @staticmethod
    def _read_json(path: Path) -> dict[str, Any] | None:
        if not path.exists():
            return None
        return json.loads(path.read_text(encoding="utf-8"))

    def get_models_info(self) -> dict[str, Any]:
        return {
            "availability": self.availability,
            "metrics": {
                "text": self._read_json(settings.text_models_dir / "metrics.json"),
                "image": self._read_json(settings.image_models_dir / "metrics.json"),
                "audio": None,
                "video": None,
            },
        }


registry = DetectorRegistry()
