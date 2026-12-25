"""Clean, parse, deduplicate, and unify all raw text datasets.

Inputs (read-only from <project>/image datasets/):
  - SMS PHISHING DATASET.../Dataset_5971.csv         (ham / spam / smishing)
  - sms+spam+collection/SMSSpamCollection            (ham / spam)
  - Smishing-Dataset-IMC25-main/dataset/final_dataset_output.csv (scam types & lures)
  - SMS PHISHING DATASET.../phishing-datasets/phishing-2015..2025 (phishing mbox)
  - BG/ (Bruce Guenter spam archive)
  - SH/ (Project Honey Pot + SpamAssassin spam)
  - GP/ (spam .eml archive; skips duplicate GP/part8/SH/)

Outputs (<project>/backend/data/text/):
  - sms_clean.csv
  - scam_types_clean.csv
  - email_clean.csv
  - data_summary.json
"""

from __future__ import annotations

import csv
import email
import email.policy
import hashlib
import json
import mailbox
import os
import sys
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

import pandas as pd

PROJECT_ROOT = Path(__file__).resolve().parents[3]
RAW_DIR = PROJECT_ROOT / "text datasets"
if not RAW_DIR.exists():
    RAW_DIR = PROJECT_ROOT / "image datasets"
OUT_DIR = PROJECT_ROOT / "backend" / "data" / "text"

# Ensure local imports work whether run as script or module
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from backend.ml.text.features import extract_text_signals, normalize_whitespace, strip_html

SMS_LABEL_PRIORITY = {"ham": 1, "spam": 2, "smishing": 3}
MAX_EMAIL_BODY_CHARS = 8000


def _dedupe_key(text: str) -> str:
    return hashlib.sha1(normalize_whitespace(text).lower().encode("utf-8", "ignore")).hexdigest()


def prepare_sms() -> dict:
    print("[1/3] Preparing SMS / Smishing dataset...")
    records: dict[str, dict] = {}
    raw_counts = Counter()

    def add_record(text: str, label: str, source: str) -> None:
        text = normalize_whitespace(text)
        label = (label or "").strip().lower()
        if not text or label not in SMS_LABEL_PRIORITY:
            return
        raw_counts[source] += 1
        key = _dedupe_key(text)
        existing = records.get(key)
        if existing is None or SMS_LABEL_PRIORITY[label] > SMS_LABEL_PRIORITY[existing["label"]]:
            sig = extract_text_signals(text)
            records[key] = {
                "text": text,
                "label": label,
                "binary_label": "ham" if label == "ham" else "threat",
                "source": source,
                "has_url": sig["has_url"],
                "has_shortened_url": sig["has_shortened_url"],
                "has_email": sig["has_email"],
                "has_phone": sig["has_phone"],
                "has_currency": sig["has_currency"],
                "urgency_count": sig["urgency_count"],
            }

    # Dataset_5971.csv
    ds_5971 = (
        RAW_DIR
        / "SMS PHISHING DATASET FOR MACHINE LEARNING AND PATTERN RECOGNITION"
        / "Dataset_5971.csv"
    )
    if ds_5971.exists():
        with ds_5971.open("r", encoding="utf-8", errors="replace", newline="") as fh:
            reader = csv.DictReader(fh)
            for row in reader:
                add_record(row.get("TEXT", ""), row.get("LABEL", ""), "Dataset_5971")

    # SMSSpamCollection (TSV)
    sms_uci = RAW_DIR / "sms+spam+collection" / "SMSSpamCollection"
    if sms_uci.exists():
        with sms_uci.open("r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if "\t" not in line:
                    continue
                label, text = line.split("\t", 1)
                add_record(text, label, "SMSSpamCollection")

    df = pd.DataFrame(records.values())
    out_path = OUT_DIR / "sms_clean.csv"
    df.to_csv(out_path, index=False)

    label_counts = df["label"].value_counts().to_dict() if not df.empty else {}
    print(f"    Raw rows: {sum(raw_counts.values())} -> Deduplicated: {len(df)} | {label_counts}")
    return {
        "output_file": str(out_path.relative_to(PROJECT_ROOT)),
        "raw_by_source": dict(raw_counts),
        "deduped_count": len(df),
        "duplicates_removed": sum(raw_counts.values()) - len(df),
        "label_counts": label_counts,
    }


def prepare_scam_types() -> dict:
    print("[2/3] Preparing IMC'25 Scam-Type & Lure dataset...")
    imc_csv = RAW_DIR / "Smishing-Dataset-IMC25-main" / "dataset" / "final_dataset_output.csv"
    records: dict[str, dict] = {}
    raw_total = 0
    skipped_untranslated = 0
    skipped_empty_label = 0

    if imc_csv.exists():
        with imc_csv.open("r", encoding="utf-8", errors="replace", newline="") as fh:
            reader = csv.DictReader(fh)
            for row in reader:
                raw_total += 1
                scam_type = (row.get("scam_type") or "").strip().lower()
                if not scam_type:
                    skipped_empty_label += 1
                    continue

                lang = (row.get("language") or "").strip()
                orig_text = normalize_whitespace(row.get("text") or "")
                translation = normalize_whitespace(row.get("translation") or "")

                if lang.lower() == "english":
                    model_text = orig_text
                elif translation:
                    model_text = translation
                else:
                    skipped_untranslated += 1
                    continue

                if not model_text:
                    continue

                key = _dedupe_key(model_text)
                existing = records.get(key)
                lure = (row.get("lure_principles") or "").strip().lower()
                if existing is None or (not existing["lure_principles"] and lure):
                    records[key] = {
                        "text": model_text,
                        "language": lang or "Unknown",
                        "scam_type": scam_type,
                        "lure_principles": lure,
                        "url_shortener": (row.get("url_shortener") or "").strip(),
                        "named_entity": (row.get("named_entity") or "").strip(),
                        "sender_id": (row.get("sender_id") or "").strip(),
                    }

    df = pd.DataFrame(records.values())
    out_path = OUT_DIR / "scam_types_clean.csv"
    df.to_csv(out_path, index=False)

    scam_counts = df["scam_type"].value_counts().to_dict() if not df.empty else {}
    print(
        f"    Raw rows: {raw_total} -> Deduplicated: {len(df)} "
        f"(skipped empty_label={skipped_empty_label}, untranslated={skipped_untranslated})"
    )
    print(f"    Scam types: {scam_counts}")
    return {
        "output_file": str(out_path.relative_to(PROJECT_ROOT)),
        "raw_count": raw_total,
        "skipped_empty_label": skipped_empty_label,
        "skipped_untranslated": skipped_untranslated,
        "deduped_count": len(df),
        "scam_type_counts": scam_counts,
    }


def _extract_email_parts(msg: email.message.Message) -> tuple[str, str, str, int]:
    """Return (subject, sender, body, has_html)."""
    subject = ""
    sender = ""
    try:
        subject = normalize_whitespace(str(msg.get("subject", "") or ""))
    except Exception:
        subject = ""
    try:
        sender = normalize_whitespace(str(msg.get("from", "") or ""))
    except Exception:
        sender = ""

    plain_parts: list[str] = []
    html_parts: list[str] = []
    has_html = 0

    try:
        if msg.is_multipart():
            for part in msg.walk():
                ctype = (part.get_content_type() or "").lower()
                disp = str(part.get("Content-Disposition") or "").lower()
                if "attachment" in disp:
                    continue
                if ctype not in ("text/plain", "text/html"):
                    continue
                payload = part.get_payload(decode=True)
                if not payload:
                    continue
                charset = part.get_content_charset() or "utf-8"
                try:
                    decoded = payload.decode(charset, errors="replace")
                except LookupError:
                    decoded = payload.decode("utf-8", errors="replace")
                if ctype == "text/plain":
                    plain_parts.append(decoded)
                else:
                    has_html = 1
                    html_parts.append(decoded)
        else:
            ctype = (msg.get_content_type() or "").lower()
            payload = msg.get_payload(decode=True)
            if payload:
                charset = msg.get_content_charset() or "utf-8"
                try:
                    decoded = payload.decode(charset, errors="replace")
                except LookupError:
                    decoded = payload.decode("utf-8", errors="replace")
                if ctype == "text/html":
                    has_html = 1
                    html_parts.append(decoded)
                else:
                    plain_parts.append(decoded)
    except Exception:
        pass

    if plain_parts:
        body = normalize_whitespace(" ".join(plain_parts))
    elif html_parts:
        body = strip_html(" ".join(html_parts))
    else:
        body = ""

    if len(body) > MAX_EMAIL_BODY_CHARS:
        body = body[:MAX_EMAIL_BODY_CHARS]

    return subject, sender, body, has_html


def _parse_email_bytes(raw_bytes: bytes) -> tuple[str, str, str, int]:
    msg = email.message_from_bytes(raw_bytes, policy=email.policy.default)
    return _extract_email_parts(msg)


def prepare_emails() -> dict:
    print("[3/3] Preparing Email (Spam & Phishing) dataset...")
    seen_hashes: set[str] = set()
    rows: list[dict] = []
    raw_by_source = Counter()
    kept_by_source = Counter()
    errors_by_source = Counter()
    skipped_duplicate_sh = 0

    def add_email(subject: str, sender: str, body: str, has_html: int, label: str, source: str) -> None:
        raw_by_source[source] += 1
        combined = normalize_whitespace(f"{subject} {body}")
        if len(combined) < 15:
            return
        key = _dedupe_key(f"{subject}\n{body[:2000]}")
        if key in seen_hashes:
            return
        seen_hashes.add(key)
        sig = extract_text_signals(combined)
        kept_by_source[source] += 1
        rows.append(
            {
                "subject": subject[:500],
                "sender": sender[:300],
                "body": body,
                "label": label,
                "source": source,
                "has_html": has_html,
                "has_url": sig["has_url"],
                "url_count": sig["url_count"],
                "has_shortened_url": sig["has_shortened_url"],
                "has_ip_url": sig["has_ip_url"],
                "has_currency": sig["has_currency"],
                "urgency_count": sig["urgency_count"],
            }
        )

    # 1. Nazario Phishing mbox files (phishing-2015..2025)
    phish_dir = (
        RAW_DIR
        / "SMS PHISHING DATASET FOR MACHINE LEARNING AND PATTERN RECOGNITION"
        / "phishing-datasets"
    )
    if phish_dir.exists():
        for mbox_file in sorted(phish_dir.iterdir()):
            if not mbox_file.is_file() or mbox_file.name.startswith("."):
                continue
            print(f"    Parsing {mbox_file.name}...")
            try:
                mbox = mailbox.mbox(str(mbox_file), factory=None)
                for msg_bytes in mbox:
                    try:
                        raw = msg_bytes.as_bytes() if hasattr(msg_bytes, "as_bytes") else bytes(msg_bytes)
                        subject, sender, body, has_html = _parse_email_bytes(raw)
                        add_email(subject, sender, body, has_html, "phishing", "NazarioPhishing")
                    except Exception:
                        errors_by_source["NazarioPhishing"] += 1
                mbox.close()
            except Exception as exc:
                print(f"    WARNING: failed to read {mbox_file.name}: {exc}")
                errors_by_source["NazarioPhishing"] += 1

    # 2. BG (Bruce Guenter spam archive)
    bg_dir = RAW_DIR / "BG"
    if bg_dir.exists():
        print("    Parsing BG/...")
        for dirpath, _, filenames in os.walk(bg_dir):
            for fname in filenames:
                if fname == ".DS_Store" or not fname.endswith(".txt"):
                    continue
                fpath = Path(dirpath) / fname
                try:
                    subject, sender, body, has_html = _parse_email_bytes(fpath.read_bytes())
                    add_email(subject, sender, body, has_html, "spam", "BG")
                except Exception:
                    errors_by_source["BG"] += 1

    # 3. SH (Project Honey Pot + SpamAssassin spam)
    sh_dir = RAW_DIR / "SH"
    if sh_dir.exists():
        print("    Parsing SH/...")
        for dirpath, _, filenames in os.walk(sh_dir):
            for fname in filenames:
                if fname == ".DS_Store":
                    continue
                fpath = Path(dirpath) / fname
                try:
                    subject, sender, body, has_html = _parse_email_bytes(fpath.read_bytes())
                    add_email(subject, sender, body, has_html, "spam", "SH")
                except Exception:
                    errors_by_source["SH"] += 1

    # 4. GP (.eml archive, SKIPPING duplicate GP/part8/SH/)
    gp_dir = RAW_DIR / "GP"
    if gp_dir.exists():
        print("    Parsing GP/ (skipping duplicate GP/part8/SH/)...")
        for dirpath, dirnames, filenames in os.walk(gp_dir):
            rel_parts = Path(dirpath).relative_to(gp_dir).parts
            if "SH" in dirnames:
                dirnames.remove("SH")
                skipped_duplicate_sh += 1
            if "SH" in rel_parts:
                continue
            for fname in filenames:
                if fname == ".DS_Store" or not fname.endswith(".eml"):
                    continue
                fpath = Path(dirpath) / fname
                try:
                    subject, sender, body, has_html = _parse_email_bytes(fpath.read_bytes())
                    add_email(subject, sender, body, has_html, "spam", "GP")
                except Exception:
                    errors_by_source["GP"] += 1

    df = pd.DataFrame(rows)
    out_path = OUT_DIR / "email_clean.csv"
    df.to_csv(out_path, index=False)

    label_counts = df["label"].value_counts().to_dict() if not df.empty else {}
    has_ham = "ham" in label_counts
    print(f"    Raw parsed: {sum(raw_by_source.values())} -> Deduplicated: {len(df)} | {label_counts}")
    print(f"    Kept by source: {dict(kept_by_source)} | Parse errors: {dict(errors_by_source)}")
    return {
        "output_file": str(out_path.relative_to(PROJECT_ROOT)),
        "raw_by_source": dict(raw_by_source),
        "kept_by_source": dict(kept_by_source),
        "errors_by_source": dict(errors_by_source),
        "skipped_duplicate_sh_dirs": skipped_duplicate_sh,
        "deduped_count": len(df),
        "label_counts": label_counts,
        "has_ham_emails": has_ham,
    }


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    summary = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "sms": prepare_sms(),
        "scam_types": prepare_scam_types(),
        "email": prepare_emails(),
    }
    summary_path = OUT_DIR / "data_summary.json"
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(f"\nDone! Summary written to {summary_path.relative_to(PROJECT_ROOT)}")


if __name__ == "__main__":
    main()
