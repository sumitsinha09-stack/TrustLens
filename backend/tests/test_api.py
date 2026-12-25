"""Integration tests for TrustLens FastAPI backend (Phase 3)."""

from __future__ import annotations

import io
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from backend.app.database import Base, get_db
from backend.app.main import app

PROJECT_ROOT = Path(__file__).resolve().parents[2]


@pytest.fixture()
def client(tmp_path: Path):
    test_db = tmp_path / "test_trustlens.db"
    engine = create_engine(f"sqlite:///{test_db}", connect_args={"check_same_thread": False})
    TestingSession = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    Base.metadata.create_all(bind=engine)

    def override_get_db():
        db = TestingSession()
        try:
            yield db
        finally:
            db.close()

    app.dependency_overrides[get_db] = override_get_db
    with TestClient(app) as tc:
        yield tc
    app.dependency_overrides.clear()


def test_health_and_models(client: TestClient) -> None:
    r = client.get("/api/health")
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ok"
    assert body["modalities"]["text_sms"] is True
    assert body["modalities"]["text_email"] is True
    assert body["modalities"]["image_tampering"] is True
    assert body["modalities"]["audio"] is False
    assert body["modalities"]["video"] is False

    m = client.get("/api/models")
    assert m.status_code == 200
    assert m.json()["metrics"]["text"] is not None
    assert m.json()["metrics"]["image"] is not None


def test_scan_sms_ham_and_smishing(client: TestClient) -> None:
    ham = client.post("/api/scan/sms", json={"text": "Hey, see you at lunch at 1pm?"})
    assert ham.status_code == 200
    assert ham.json()["verdict"] == "ham"
    assert ham.json()["risk_level"] == "low"

    smish = client.post(
        "/api/scan/sms",
        json={
            "text": "URGENT: Your bank account is suspended! Verify KYC at http://bit.ly/fake99 immediately."
        },
    )
    assert smish.status_code == 200
    data = smish.json()
    assert data["verdict"] == "smishing"
    assert data["risk_level"] == "high"
    assert data["scam_type"] == "banking"
    assert len(data["red_flags"]) >= 1


def test_scan_email_phishing_and_spam(client: TestClient) -> None:
    phish = client.post(
        "/api/scan/email",
        json={
            "subject": "Verify your PayPal account immediately",
            "body": "Your account will be suspended in 24 hours. Click http://192.168.1.10/login now.",
        },
    )
    assert phish.status_code == 200
    assert phish.json()["verdict"] == "phishing"
    assert phish.json()["risk_level"] == "high"

    spam = client.post(
        "/api/scan/email",
        json={
            "subject": "Cheapest meds online - 80% OFF!",
            "body": "Buy discount pills with no prescription required. Worldwide shipping.",
        },
    )
    assert spam.status_code == 200
    assert spam.json()["verdict"] == "spam"


def test_scan_image_and_ela_heatmap(client: TestClient) -> None:
    # Create a tiny valid synthetic JPEG in memory
    buf = io.BytesIO()
    Image.new("RGB", (256, 256), color=(120, 150, 180)).save(buf, format="JPEG", quality=92)
    buf.seek(0)

    r = client.post(
        "/api/scan/image",
        files={"file": ("sample.jpg", buf.getvalue(), "image/jpeg")},
        data={"include_ela": "true"},
    )
    assert r.status_code == 200
    data = r.json()
    assert data["modality"] == "image_tampering"
    assert data["verdict"] in ("authentic", "tampered")
    assert data["ela_heatmap_base64"].startswith("data:image/png;base64,")
    assert data["image_dimensions"] == {"width": 256, "height": 256}

    # Test real CASIA2 tampered sample if present on disk
    tp_sample = PROJECT_ROOT / "image dataset" / "CASIA2" / "Tp" / "Tp_D_CNN_M_N_pla00042_pla00042_10976.jpg"
    if tp_sample.exists():
        r2 = client.post(
            "/api/scan/image",
            files={"file": (tp_sample.name, tp_sample.read_bytes(), "image/jpeg")},
            data={"include_ela": "false"},
        )
        assert r2.status_code == 200
        assert r2.json()["verdict"] == "tampered"
        assert r2.json()["ela_heatmap_base64"] is None

    # Invalid file should return 400
    bad = client.post(
        "/api/scan/image",
        files={"file": ("not_an_image.txt", b"hello world", "text/plain")},
    )
    assert bad.status_code == 400


def test_audio_and_video_placeholders(client: TestClient) -> None:
    assert client.post("/api/scan/audio").status_code == 501
    assert client.post("/api/scan/video").status_code == 501


def test_history_stats_and_delete(client: TestClient) -> None:
    s1 = client.post("/api/scan/sms", json={"text": "See you tonight at dinner!"}).json()
    s2 = client.post(
        "/api/scan/sms",
        json={"text": "URGENT: Package held at customs, pay $2 now: http://cutt.ly/abc123"},
    ).json()

    hist = client.get("/api/history")
    assert hist.status_code == 200
    assert hist.json()["total"] == 2
    assert len(hist.json()["items"]) == 2

    detail = client.get(f"/api/history/{s2['id']}")
    assert detail.status_code == 200
    assert detail.json()["details"]["scam_type"] == "delivery"

    stats = client.get("/api/stats")
    assert stats.status_code == 200
    assert stats.json()["total_scans"] == 2
    assert stats.json()["by_modality"]["text_sms"] == 2

    deleted = client.delete(f"/api/history/{s1['id']}")
    assert deleted.status_code == 200
    assert deleted.json()["deleted"] is True
    assert client.get(f"/api/history/{s1['id']}").status_code == 404
    assert client.get("/api/history").json()["total"] == 1
