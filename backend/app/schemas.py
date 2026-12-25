"""Pydantic request and response schemas for TrustLens API."""

from __future__ import annotations

from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field


class SmsScanRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=5000, description="SMS or chat message text")


class EmailScanRequest(BaseModel):
    subject: str = Field(default="", max_length=500)
    body: str = Field(..., min_length=1, max_length=20000)


class ScanResponse(BaseModel):
    id: int
    modality: str
    input_preview: str
    verdict: str
    risk_level: str
    threat_score: float
    confidence: float
    probabilities: dict[str, float]
    scam_type: str | None = None
    lure_principles: list[str] = Field(default_factory=list)
    red_flags: list[str] = Field(default_factory=list)
    signals: dict[str, Any] = Field(default_factory=dict)
    image_dimensions: dict[str, int] | None = None
    threshold_used: float | None = None
    ela_heatmap_base64: str | None = None
    note: str | None = None
    created_at: datetime


class ScanHistoryItem(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    modality: str
    input_preview: str
    verdict: str
    risk_level: str
    threat_score: float
    confidence: float
    scam_type: str | None = None
    created_at: datetime


class ScanHistoryDetail(ScanHistoryItem):
    details: dict[str, Any] = Field(default_factory=dict)


class HistoryListResponse(BaseModel):
    total: int
    limit: int
    offset: int
    items: list[ScanHistoryItem]


class StatsResponse(BaseModel):
    total_scans: int
    high_risk_scans: int
    average_threat_score: float
    by_modality: dict[str, int]
    by_verdict: dict[str, int]
    by_risk_level: dict[str, int]


class HealthResponse(BaseModel):
    status: str
    app_name: str
    version: str
    modalities: dict[str, bool]
