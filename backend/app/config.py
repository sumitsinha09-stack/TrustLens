"""Application configuration driven by environment variables (.env optional)."""

from __future__ import annotations

from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

PROJECT_ROOT = Path(__file__).resolve().parents[2]
BACKEND_DIR = PROJECT_ROOT / "backend"
DEFAULT_SQLITE_URL = f"sqlite:///{BACKEND_DIR / 'trustlens.db'}"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=BACKEND_DIR / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "TrustLens API"
    app_version: str = "0.3.0"
    database_url: str = DEFAULT_SQLITE_URL

    # CORS origins (Flutter web dev servers + local clients)
    cors_origins: list[str] = ["*"]

    # Model paths
    text_models_dir: Path = BACKEND_DIR / "models" / "text"
    image_models_dir: Path = BACKEND_DIR / "models" / "image"

    # Tunable decision thresholds
    image_tamper_threshold: float = 0.60
    max_upload_mb: int = 15


settings = Settings()
