"""Unified risk-level mapping and extensible multi-modal fusion utilities."""

from __future__ import annotations


def score_to_risk_level(score: float) -> str:
    """Map a normalized threat score [0.0, 1.0] to a consistent risk band."""
    if score >= 0.70:
        return "high"
    if score >= 0.40:
        return "medium"
    return "low"


def fuse_scores(scores: dict[str, float], weights: dict[str, float] | None = None) -> dict[str, object]:
    """Combine threat scores from multiple modalities (e.g., OCR text + image ELA).

    Ready for Phase 5 when audio/video/OCR pipelines feed multiple signals together.
    """
    if not scores:
        return {"fused_score": 0.0, "risk_level": "low", "modalities_used": []}

    w = weights or {k: 1.0 for k in scores}
    total_w = sum(w.get(k, 1.0) for k in scores)
    weighted_avg = sum(scores[k] * w.get(k, 1.0) for k in scores) / max(total_w, 1e-9)
    # Guardrail: if any single modality detects very high risk, elevate final score slightly
    max_score = max(scores.values())
    fused = max(weighted_avg, 0.75 * max_score) if max_score >= 0.85 else weighted_avg
    fused = round(min(max(fused, 0.0), 1.0), 4)
    return {
        "fused_score": fused,
        "risk_level": score_to_risk_level(fused),
        "modalities_used": list(scores.keys()),
    }
