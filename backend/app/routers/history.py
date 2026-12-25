"""Scan history and analytics endpoints powering the Flutter dashboard."""

from __future__ import annotations

import json

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import desc, func, select
from sqlalchemy.orm import Session

from backend.app.database import get_db
from backend.app.models import ScanRecord
from backend.app.schemas import (
    HistoryListResponse,
    ScanHistoryDetail,
    ScanHistoryItem,
    StatsResponse,
)

router = APIRouter(prefix="/api", tags=["history"])


@router.get("/history", response_model=HistoryListResponse)
def list_history(
    modality: str | None = Query(default=None),
    risk_level: str | None = Query(default=None),
    limit: int = Query(default=25, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
) -> HistoryListResponse:
    stmt = select(ScanRecord)
    count_stmt = select(func.count(ScanRecord.id))

    if modality:
        stmt = stmt.where(ScanRecord.modality == modality)
        count_stmt = count_stmt.where(ScanRecord.modality == modality)
    if risk_level:
        stmt = stmt.where(ScanRecord.risk_level == risk_level)
        count_stmt = count_stmt.where(ScanRecord.risk_level == risk_level)

    total = int(db.scalar(count_stmt) or 0)
    rows = db.scalars(
        stmt.order_by(desc(ScanRecord.created_at), desc(ScanRecord.id)).offset(offset).limit(limit)
    ).all()
    return HistoryListResponse(
        total=total,
        limit=limit,
        offset=offset,
        items=[ScanHistoryItem.model_validate(r) for r in rows],
    )


@router.get("/history/{scan_id}", response_model=ScanHistoryDetail)
def get_history_item(scan_id: int, db: Session = Depends(get_db)) -> ScanHistoryDetail:
    record = db.get(ScanRecord, scan_id)
    if not record:
        raise HTTPException(status_code=404, detail="Scan record not found.")
    return ScanHistoryDetail(
        id=record.id,
        modality=record.modality,
        input_preview=record.input_preview,
        verdict=record.verdict,
        risk_level=record.risk_level,
        threat_score=record.threat_score,
        confidence=record.confidence,
        scam_type=record.scam_type,
        created_at=record.created_at,
        details=json.loads(record.details_json or "{}"),
    )


@router.delete("/history/{scan_id}")
def delete_history_item(scan_id: int, db: Session = Depends(get_db)) -> dict[str, object]:
    record = db.get(ScanRecord, scan_id)
    if not record:
        raise HTTPException(status_code=404, detail="Scan record not found.")
    db.delete(record)
    db.commit()
    return {"deleted": True, "id": scan_id}


@router.get("/stats", response_model=StatsResponse)
def get_stats(db: Session = Depends(get_db)) -> StatsResponse:
    total = int(db.scalar(select(func.count(ScanRecord.id))) or 0)
    high_risk = int(
        db.scalar(select(func.count(ScanRecord.id)).where(ScanRecord.risk_level == "high")) or 0
    )
    avg_score = float(db.scalar(select(func.avg(ScanRecord.threat_score))) or 0.0)

    by_modality = {
        str(k): int(v)
        for k, v in db.execute(
            select(ScanRecord.modality, func.count(ScanRecord.id)).group_by(ScanRecord.modality)
        ).all()
    }
    by_verdict = {
        str(k): int(v)
        for k, v in db.execute(
            select(ScanRecord.verdict, func.count(ScanRecord.id)).group_by(ScanRecord.verdict)
        ).all()
    }
    by_risk_level = {
        str(k): int(v)
        for k, v in db.execute(
            select(ScanRecord.risk_level, func.count(ScanRecord.id)).group_by(ScanRecord.risk_level)
        ).all()
    }

    return StatsResponse(
        total_scans=total,
        high_risk_scans=high_risk,
        average_threat_score=round(avg_score, 4),
        by_modality=by_modality,
        by_verdict=by_verdict,
        by_risk_level=by_risk_level,
    )
