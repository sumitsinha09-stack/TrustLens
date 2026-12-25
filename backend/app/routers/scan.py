"""Threat scanning endpoints for SMS, Email, Image (plus Audio/Video placeholders)."""

from __future__ import annotations

import base64
import json
from typing import Any

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from sqlalchemy.orm import Session

from backend.app.config import settings
from backend.app.database import get_db
from backend.app.models import ScanRecord
from backend.app.schemas import EmailScanRequest, ScanResponse, SmsScanRequest
from backend.app.services.detector_registry import registry
from backend.app.services.fusion import score_to_risk_level
from backend.ml.image.ela import make_visual_ela_bytes

router = APIRouter(prefix="/api/scan", tags=["scan"])


def _preview(text: str, limit: int = 180) -> str:
    clean = " ".join(text.split())
    return clean if len(clean) <= limit else clean[: limit - 3] + "..."


def _save_scan(
    db: Session,
    *,
    modality: str,
    input_preview: str,
    verdict: str,
    risk_level: str,
    threat_score: float,
    confidence: float,
    scam_type: str | None,
    details: dict[str, Any],
) -> ScanRecord:
    record = ScanRecord(
        modality=modality,
        input_preview=input_preview,
        verdict=verdict,
        risk_level=risk_level,
        threat_score=threat_score,
        confidence=confidence,
        scam_type=scam_type,
        details_json=json.dumps(details),
    )
    db.add(record)
    db.commit()
    db.refresh(record)
    return record


@router.post("/sms", response_model=ScanResponse)
def scan_sms(payload: SmsScanRequest, db: Session = Depends(get_db)) -> ScanResponse:
    if not registry.text_available:
        raise HTTPException(status_code=503, detail="Text SMS model is not available.")

    result = registry.get_text().predict_sms(payload.text)
    preview = _preview(payload.text)
    risk_level = score_to_risk_level(result["threat_score"])

    details = {
        "probabilities": result["probabilities"],
        "scam_type": result["scam_type"],
        "lure_principles": result["lure_principles"],
        "red_flags": result["red_flags"],
        "signals": result["signals"],
    }
    record = _save_scan(
        db,
        modality=result["modality"],
        input_preview=preview,
        verdict=result["verdict"],
        risk_level=risk_level,
        threat_score=result["threat_score"],
        confidence=result["confidence"],
        scam_type=result["scam_type"],
        details=details,
    )
    return ScanResponse(
        id=record.id,
        modality=record.modality,
        input_preview=record.input_preview,
        verdict=record.verdict,
        risk_level=record.risk_level,
        threat_score=record.threat_score,
        confidence=record.confidence,
        probabilities=result["probabilities"],
        scam_type=result["scam_type"],
        lure_principles=result["lure_principles"],
        red_flags=result["red_flags"],
        signals=result["signals"],
        created_at=record.created_at,
    )


@router.post("/email", response_model=ScanResponse)
def scan_email(payload: EmailScanRequest, db: Session = Depends(get_db)) -> ScanResponse:
    if not registry.availability["text_email"]:
        raise HTTPException(status_code=503, detail="Text Email model is not available.")

    result = registry.get_text().predict_email(payload.subject, payload.body)
    probs = result["probabilities"]
    if result["supports_ham"]:
        threat_score = round(1.0 - probs.get("ham", 0.0), 4)
    else:
        # Phishing is treated as high risk; spam as medium risk until ham emails are added
        threat_score = round(
            min(1.0, probs.get("phishing", 0.0) * 1.0 + probs.get("spam", 0.0) * 0.65),
            4,
        )
    risk_level = score_to_risk_level(threat_score)
    preview = _preview(f"{payload.subject} — {payload.body}" if payload.subject else payload.body)

    details = {
        "probabilities": probs,
        "red_flags": result["red_flags"],
        "signals": result["signals"],
        "note": result.get("note"),
    }
    record = _save_scan(
        db,
        modality=result["modality"],
        input_preview=preview,
        verdict=result["verdict"],
        risk_level=risk_level,
        threat_score=threat_score,
        confidence=result["confidence"],
        scam_type=None,
        details=details,
    )
    return ScanResponse(
        id=record.id,
        modality=record.modality,
        input_preview=record.input_preview,
        verdict=record.verdict,
        risk_level=record.risk_level,
        threat_score=record.threat_score,
        confidence=record.confidence,
        probabilities=probs,
        red_flags=result["red_flags"],
        signals=result["signals"],
        note=result.get("note"),
        created_at=record.created_at,
    )


@router.post("/image", response_model=ScanResponse)
async def scan_image(
    file: UploadFile = File(...),
    include_ela: bool = Form(default=True),
    db: Session = Depends(get_db),
) -> ScanResponse:
    if not registry.image_available:
        raise HTTPException(status_code=503, detail="Image tampering model is not available.")

    raw = await file.read()
    if not raw:
        raise HTTPException(status_code=400, detail="Uploaded file is empty.")

    max_bytes = settings.max_upload_mb * 1024 * 1024
    if len(raw) > max_bytes:
        raise HTTPException(
            status_code=413,
            detail=f"Image exceeds max allowed size ({settings.max_upload_mb} MB).",
        )

    try:
        result = registry.get_image().predict(raw)
        ela_data_url = None
        if include_ela:
            ela_png = make_visual_ela_bytes(raw)
            ela_data_url = "data:image/png;base64," + base64.b64encode(ela_png).decode("ascii")
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Could not process image: {exc}") from exc

    threshold = settings.image_tamper_threshold
    tampered_score = result["tampered_score"]
    verdict = "tampered" if tampered_score >= threshold else "authentic"
    confidence = result["probabilities"][verdict]
    risk_level = score_to_risk_level(tampered_score)
    red_flags = (
        ["Detected compression/editing inconsistencies across image regions (RGB+ELA)"]
        if verdict == "tampered"
        else []
    )
    filename = file.filename or "uploaded_image"

    details = {
        "probabilities": result["probabilities"],
        "image_dimensions": result["image_dimensions"],
        "threshold_used": threshold,
        "red_flags": red_flags,
    }
    record = _save_scan(
        db,
        modality=result["modality"],
        input_preview=_preview(filename),
        verdict=verdict,
        risk_level=risk_level,
        threat_score=tampered_score,
        confidence=confidence,
        scam_type=None,
        details=details,
    )
    return ScanResponse(
        id=record.id,
        modality=record.modality,
        input_preview=record.input_preview,
        verdict=record.verdict,
        risk_level=record.risk_level,
        threat_score=record.threat_score,
        confidence=record.confidence,
        probabilities=result["probabilities"],
        red_flags=red_flags,
        image_dimensions=result["image_dimensions"],
        threshold_used=threshold,
        ela_heatmap_base64=ela_data_url,
        created_at=record.created_at,
    )


@router.post("/audio")
def scan_audio_placeholder() -> dict[str, str]:
    raise HTTPException(
        status_code=501,
        detail="Audio scanning module is planned for Phase 5. Add an audio dataset to enable it.",
    )


@router.post("/video")
def scan_video_placeholder() -> dict[str, str]:
    raise HTTPException(
        status_code=501,
        detail="Video scanning module is planned for Phase 5. Add a video dataset to enable it.",
    )
