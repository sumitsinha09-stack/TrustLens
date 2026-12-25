"""Health and model-metadata endpoints."""

from __future__ import annotations

from fastapi import APIRouter

from backend.app.config import settings
from backend.app.schemas import HealthResponse
from backend.app.services.detector_registry import registry

router = APIRouter(prefix="/api", tags=["health"])


@router.get("/health", response_model=HealthResponse)
def health_check() -> HealthResponse:
    return HealthResponse(
        status="ok",
        app_name=settings.app_name,
        version=settings.app_version,
        modalities=registry.availability,
    )


@router.get("/models")
def models_info() -> dict:
    return registry.get_models_info()
