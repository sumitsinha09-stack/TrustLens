"""Reusable text preprocessing and heuristic threat-signal extraction.

Shared by training scripts (Phase 1) and the FastAPI service (Phase 2),
and designed to accept OCR text (from images) or transcripts (from audio/video).
"""

from __future__ import annotations

import html
import re
from typing import Any

URL_RE = re.compile(
    r"(?:https?://|www\.)[^\s<>\"')\]}]+|"
    r"\b[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+\/(?:[^\s<>\"')\]}]*)",
    re.IGNORECASE,
)
IP_URL_RE = re.compile(r"https?://\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?(?:/|\b)", re.IGNORECASE)
EMAIL_RE = re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")
PHONE_RE = re.compile(r"(?:\+?\d{1,3}[\s.-]?)?(?:\(?\d{2,5}\)?[\s.-]?)?\d{3,5}[\s.-]?\d{3,5}\b")
HTML_TAG_RE = re.compile(r"<[^>]+>")
SCRIPT_STYLE_RE = re.compile(r"<(script|style)[^>]*>.*?</\1>", re.IGNORECASE | re.DOTALL)
WHITESPACE_RE = re.compile(r"\s+")
CURRENCY_RE = re.compile(
    r"(?:[$€£₹¥]|(?:\b(?:rs\.?|inr|usd|eur|gbp|rupees?|dollars?|euros?|pounds?)\b))",
    re.IGNORECASE,
)

SHORTENER_DOMAINS = (
    "bit.ly",
    "tinyurl.com",
    "cutt.ly",
    "t.co",
    "rb.gy",
    "is.gd",
    "goo.gl",
    "shorturl.at",
    "ow.ly",
    "tiny.cc",
    "buff.ly",
    "lnkd.in",
    "rebrand.ly",
    "s.id",
    "v.gd",
    "clk.im",
    "short.io",
)

URGENCY_PATTERNS = [
    r"\burgent(?:ly)?\b",
    r"\bimmediately\b",
    r"\bact now\b",
    r"\bsuspend(?:ed|ing)?\b",
    r"\bblock(?:ed)?\b",
    r"\block(?:ed)?\b",
    r"\bverif(?:y|ication)\b",
    r"\bconfirm\b",
    r"\bexpire[sd]?\b",
    r"\bfinal notice\b",
    r"\bunpaid\b",
    r"\boverdue\b",
    r"\bheld\b",
    r"\bwithin 24\s*(?:h|hr|hrs|hours)\b",
    r"\bclick (?:here|the link|below)\b",
    r"\blimited time\b",
    r"\bclaim (?:now|your)\b",
    r"\bprize\b",
    r"\bwinner\b",
    r"\bwon\b",
    r"\bkyc\b",
    r"\botp\b",
    r"\brefund\b",
    r"\baccount\b",
]
URGENCY_RE = re.compile("|".join(URGENCY_PATTERNS), re.IGNORECASE)


def strip_html(text: str) -> str:
    """Remove script/style blocks and HTML tags while keeping readable text."""
    if not text:
        return ""
    cleaned = SCRIPT_STYLE_RE.sub(" ", text)
    cleaned = HTML_TAG_RE.sub(" ", cleaned)
    cleaned = html.unescape(cleaned)
    return normalize_whitespace(cleaned)


def normalize_whitespace(text: str) -> str:
    """Replace control chars and collapse whitespace."""
    if not text:
        return ""
    text = text.replace("\x00", " ").replace("\ufeff", " ").replace("\u200b", "")
    return WHITESPACE_RE.sub(" ", text).strip()


def _is_shortened_url(url: str) -> bool:
    u = url.lower()
    for domain in SHORTENER_DOMAINS:
        if f"//{domain}/" in u or u.startswith(f"{domain}/") or f"www.{domain}/" in u:
            return True
    return False


def _filter_phone_matches(text: str) -> list[str]:
    matches = []
    for m in PHONE_RE.findall(text):
        digits = re.sub(r"\D", "", m)
        # Require 7-15 digits and skip 4-digit years or tiny numbers
        if 7 <= len(digits) <= 15:
            matches.append(m.strip())
    return matches


def extract_text_signals(text: str) -> dict[str, Any]:
    """Extract structured indicators and human-readable red flags from text."""
    text = normalize_whitespace(text or "")
    urls = URL_RE.findall(text)
    shortened = [u for u in urls if _is_shortened_url(u)]
    ip_urls = IP_URL_RE.findall(text)
    emails = EMAIL_RE.findall(text)
    phones = _filter_phone_matches(text)
    has_currency = bool(CURRENCY_RE.search(text))
    urgency_matches = sorted({m.group(0).lower() for m in URGENCY_RE.finditer(text)})

    flags: list[str] = []
    if ip_urls:
        flags.append("Contains a raw IP-address link (common phishing indicator)")
    if shortened:
        flags.append(f"Contains shortened link(s): {', '.join(shortened[:3])}")
    elif urls:
        flags.append(f"Contains {len(urls)} external link(s)")
    if urgency_matches:
        sample = ", ".join(urgency_matches[:5])
        flags.append(f"Urgency / action-trigger wording detected ({sample})")
    if has_currency and (urls or phones):
        flags.append("Mentions money/currency alongside a link or phone number")
    if phones and (urls or urgency_matches):
        flags.append("Includes callback phone number with suspicious cues")

    return {
        "urls": urls[:10],
        "url_count": len(urls),
        "has_url": int(bool(urls)),
        "shortened_urls": shortened[:5],
        "has_shortened_url": int(bool(shortened)),
        "has_ip_url": int(bool(ip_urls)),
        "emails": emails[:5],
        "has_email": int(bool(emails)),
        "phones": phones[:5],
        "has_phone": int(bool(phones)),
        "has_currency": int(has_currency),
        "urgency_keywords": urgency_matches[:10],
        "urgency_count": len(urgency_matches),
        "risk_flags": flags,
    }
