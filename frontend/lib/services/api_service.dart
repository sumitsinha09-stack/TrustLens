import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/scan_models.dart';

class TrustLensApiService {
  String baseUrl;

  TrustLensApiService({this.baseUrl = 'http://127.0.0.1:8000'});

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalized = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$normalized$path').replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> checkHealth() async {
    final res = await http
        .get(_uri('/api/health'))
        .timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) {
      throw Exception('Health check failed (${res.statusCode})');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getModelsInfo() async {
    final res = await http
        .get(_uri('/api/models'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Could not fetch models info (${res.statusCode})');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<ScanResult> scanSms(String text) async {
    final res = await http
        .post(
          _uri('/api/scan/sms'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'text': text}),
        )
        .timeout(const Duration(seconds: 20));
    return _parseScanResponse(res);
  }

  Future<ScanResult> scanEmail({
    required String subject,
    required String body,
  }) async {
    final res = await http
        .post(
          _uri('/api/scan/email'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'subject': subject, 'body': body}),
        )
        .timeout(const Duration(seconds: 20));
    return _parseScanResponse(res);
  }

  Future<ScanResult> scanImage({
    required Uint8List bytes,
    required String filename,
    bool includeEla = true,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/scan/image'))
      ..fields['include_ela'] = includeEla.toString()
      ..files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );

    final streamed = await req.send().timeout(const Duration(seconds: 40));
    final res = await http.Response.fromStream(streamed);
    return _parseScanResponse(res, originalImageBytes: bytes);
  }

  Future<List<HistoryItem>> getHistory({
    String? modality,
    String? riskLevel,
    int limit = 50,
  }) async {
    final query = <String, String>{'limit': '$limit'};
    if (modality != null && modality.isNotEmpty) query['modality'] = modality;
    if (riskLevel != null && riskLevel.isNotEmpty) {
      query['risk_level'] = riskLevel;
    }

    final res = await http
        .get(_uri('/api/history', query))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Failed to load history (${res.statusCode})');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final items = (data['items'] as List?) ?? [];
    return items
        .map((e) => HistoryItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> getHistoryDetail(int id) async {
    final res = await http
        .get(_uri('/api/history/$id'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Failed to load scan details (${res.statusCode})');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<void> deleteHistoryItem(int id) async {
    final res = await http
        .delete(_uri('/api/history/$id'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Failed to delete scan (${res.statusCode})');
    }
  }

  Future<StatsData> getStats() async {
    final res = await http
        .get(_uri('/api/stats'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Failed to load stats (${res.statusCode})');
    }
    return StatsData.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  ScanResult _parseScanResponse(
    http.Response res, {
    Uint8List? originalImageBytes,
  }) {
    final decoded = jsonDecode(res.body);
    if (res.statusCode != 200) {
      final msg = decoded is Map
          ? (decoded['detail']?.toString() ?? 'Scan failed')
          : 'Scan failed (${res.statusCode})';
      throw Exception(msg);
    }
    return ScanResult.fromJson(
      decoded as Map<String, dynamic>,
      originalImageBytes: originalImageBytes,
    );
  }
}
