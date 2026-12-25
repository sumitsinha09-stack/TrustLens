import 'dart:convert';
import 'dart:typed_data';

enum ScanModality { sms, email, image, audio, video }

extension ScanModalityMeta on ScanModality {
  String get label {
    switch (this) {
      case ScanModality.sms:
        return 'SMS';
      case ScanModality.email:
        return 'Email';
      case ScanModality.image:
        return 'Image';
      case ScanModality.audio:
        return 'Audio';
      case ScanModality.video:
        return 'Video';
    }
  }

  String get apiKey {
    switch (this) {
      case ScanModality.sms:
        return 'text_sms';
      case ScanModality.email:
        return 'text_email';
      case ScanModality.image:
        return 'image_tampering';
      case ScanModality.audio:
        return 'audio';
      case ScanModality.video:
        return 'video';
    }
  }

  bool get isLive =>
      this == ScanModality.sms ||
      this == ScanModality.email ||
      this == ScanModality.image;
}

class QuickSample {
  final String label;
  final String emoji;
  final ScanModality modality;
  final String subject;
  final String text;

  const QuickSample({
    required this.label,
    required this.emoji,
    required this.modality,
    this.subject = '',
    required this.text,
  });
}

const List<QuickSample> kQuickSamples = [
  QuickSample(
    label: 'Try Fake Delivery',
    emoji: '📦',
    modality: ScanModality.sms,
    text:
        'USPS: Your package is held at customs due to an unpaid \$1.99 fee. Pay immediately to reschedule: http://cutt.ly/pkg123',
  ),
  QuickSample(
    label: 'Try Bank Scam',
    emoji: '🏦',
    modality: ScanModality.sms,
    text:
        'Dear customer, your SBI account will be blocked today. Verify KYC now at http://bit.ly/x7k2 to keep access.',
  ),
  QuickSample(
    label: 'Try Phishing Email',
    emoji: '🎣',
    modality: ScanModality.email,
    subject: 'Action Required: Verify your PayPal account immediately',
    text:
        'Your PayPal account will be suspended within 24 hours. Click http://192.168.1.10/login to confirm your password and billing details.',
  ),
  QuickSample(
    label: 'Try Safe Message',
    emoji: '☕',
    modality: ScanModality.sms,
    text: 'Hey! Are we still meeting for coffee at 5pm today near the library?',
  ),
];

class ScanResult {
  final int id;
  final String modality;
  final String inputPreview;
  final String verdict;
  final String riskLevel;
  final double threatScore;
  final double confidence;
  final Map<String, double> probabilities;
  final String? scamType;
  final List<String> lurePrinciples;
  final List<String> redFlags;
  final Map<String, dynamic> signals;
  final Map<String, int>? imageDimensions;
  final double? thresholdUsed;
  final String? elaHeatmapBase64;
  final String? note;
  final DateTime createdAt;

  // Kept locally so the Result card can show the original image side-by-side with ELA
  final Uint8List? originalImageBytes;

  const ScanResult({
    required this.id,
    required this.modality,
    required this.inputPreview,
    required this.verdict,
    required this.riskLevel,
    required this.threatScore,
    required this.confidence,
    required this.probabilities,
    this.scamType,
    this.lurePrinciples = const [],
    this.redFlags = const [],
    this.signals = const {},
    this.imageDimensions,
    this.thresholdUsed,
    this.elaHeatmapBase64,
    this.note,
    required this.createdAt,
    this.originalImageBytes,
  });

  factory ScanResult.fromJson(
    Map<String, dynamic> json, {
    Uint8List? originalImageBytes,
  }) {
    final rawProbs = (json['probabilities'] as Map<String, dynamic>?) ?? {};
    final dimsRaw = json['image_dimensions'] as Map<String, dynamic>?;
    return ScanResult(
      id: (json['id'] as num?)?.toInt() ?? 0,
      modality: json['modality']?.toString() ?? 'unknown',
      inputPreview: json['input_preview']?.toString() ?? '',
      verdict: json['verdict']?.toString() ?? 'unknown',
      riskLevel: json['risk_level']?.toString() ?? 'low',
      threatScore: (json['threat_score'] as num?)?.toDouble() ?? 0.0,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      probabilities: rawProbs.map(
        (k, v) => MapEntry(k, (v as num?)?.toDouble() ?? 0.0),
      ),
      scamType: json['scam_type']?.toString(),
      lurePrinciples: ((json['lure_principles'] as List?) ?? [])
          .map((e) => e.toString())
          .toList(),
      redFlags: ((json['red_flags'] as List?) ?? [])
          .map((e) => e.toString())
          .toList(),
      signals: (json['signals'] as Map<String, dynamic>?) ?? {},
      imageDimensions: dimsRaw?.map(
        (k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0),
      ),
      thresholdUsed: (json['threshold_used'] as num?)?.toDouble(),
      elaHeatmapBase64: json['ela_heatmap_base64']?.toString(),
      note: json['note']?.toString(),
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      originalImageBytes: originalImageBytes,
    );
  }

  bool get isThreat =>
      verdict == 'smishing' ||
      verdict == 'phishing' ||
      verdict == 'tampered' ||
      riskLevel == 'high';

  bool get isMedium => verdict == 'spam' || riskLevel == 'medium';

  String get friendlyHeadline {
    switch (verdict.toLowerCase()) {
      case 'smishing':
      case 'phishing':
        return 'Caught a Phish!';
      case 'tampered':
        return 'Looks Edited!';
      case 'spam':
        return 'Heads Up — Spam!';
      case 'authentic':
        return 'Looks Authentic!';
      case 'ham':
        return 'All Clear!';
      default:
        return verdict.toUpperCase();
    }
  }

  String get friendlySubtext {
    switch (verdict.toLowerCase()) {
      case 'smishing':
        return 'This message looks like a scam text (smishing).';
      case 'phishing':
        return 'This email looks like a phishing attempt.';
      case 'tampered':
        return 'We spotted editing or compression clues in this image.';
      case 'spam':
        return 'This looks like promotional or unsolicited spam.';
      case 'authentic':
        return 'No strong signs of image tampering were detected.';
      case 'ham':
        return 'This looks like a normal, safe message.';
      default:
        return 'Scan completed.';
    }
  }

  String get actionTitle {
    if (isThreat) return "Don't click or trust it!";
    if (isMedium) return 'Proceed with caution';
    return 'Looks safe to view';
  }

  String get actionBody {
    if (verdict == 'tampered') {
      return 'Double-check the original source before sharing or trusting this photo.';
    }
    if (isThreat) {
      return 'Block & report this sender. Never share OTPs, passwords, or payments.';
    }
    if (isMedium) {
      return 'Avoid clicking unknown links or sharing personal details.';
    }
    return 'Still stay alert if someone unexpectedly asks for money or codes.';
  }

  Uint8List? get elaBytes {
    if (elaHeatmapBase64 == null || elaHeatmapBase64!.isEmpty) return null;
    final parts = elaHeatmapBase64!.split(',');
    final b64 = parts.length > 1 ? parts.last : parts.first;
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }
}

class HistoryItem {
  final int id;
  final String modality;
  final String inputPreview;
  final String verdict;
  final String riskLevel;
  final double threatScore;
  final double confidence;
  final String? scamType;
  final DateTime createdAt;

  const HistoryItem({
    required this.id,
    required this.modality,
    required this.inputPreview,
    required this.verdict,
    required this.riskLevel,
    required this.threatScore,
    required this.confidence,
    this.scamType,
    required this.createdAt,
  });

  factory HistoryItem.fromJson(Map<String, dynamic> json) {
    return HistoryItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      modality: json['modality']?.toString() ?? 'unknown',
      inputPreview: json['input_preview']?.toString() ?? '',
      verdict: json['verdict']?.toString() ?? 'unknown',
      riskLevel: json['risk_level']?.toString() ?? 'low',
      threatScore: (json['threat_score'] as num?)?.toDouble() ?? 0.0,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      scamType: json['scam_type']?.toString(),
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class StatsData {
  final int totalScans;
  final int highRiskScans;
  final double averageThreatScore;
  final Map<String, int> byModality;
  final Map<String, int> byVerdict;
  final Map<String, int> byRiskLevel;

  const StatsData({
    required this.totalScans,
    required this.highRiskScans,
    required this.averageThreatScore,
    required this.byModality,
    required this.byVerdict,
    required this.byRiskLevel,
  });

  factory StatsData.fromJson(Map<String, dynamic> json) {
    Map<String, int> toIntMap(dynamic raw) {
      final m = (raw as Map<String, dynamic>?) ?? {};
      return m.map((k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0));
    }

    return StatsData(
      totalScans: (json['total_scans'] as num?)?.toInt() ?? 0,
      highRiskScans: (json['high_risk_scans'] as num?)?.toInt() ?? 0,
      averageThreatScore:
          (json['average_threat_score'] as num?)?.toDouble() ?? 0.0,
      byModality: toIntMap(json['by_modality']),
      byVerdict: toIntMap(json['by_verdict']),
      byRiskLevel: toIntMap(json['by_risk_level']),
    );
  }
}
