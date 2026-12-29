import 'package:http/http.dart' as http;

import '../../core/constants.dart';
import 'api_support.dart';

/// Client kurs referensi USD→IDR dari Frankfurter (tanpa API key).
class FrankfurterClient {
  FrankfurterClient(
    this.client, {
    DateTime Function()? clock,
    this.timeout = defaultApiTimeout,
  }) : _clock = clock ?? DateTime.now;

  final http.Client client;
  final DateTime Function() _clock;
  final Duration timeout;

  Future<double> fetchUsdIdr() async {
    try {
      return await _fetch(
        Uri.parse(Endpoints.frankfurterUsdIdrUrl),
        _parseRate,
      );
    } on ApiException catch (error) {
      final canFallback =
          error.kind == ApiFailureKind.invalidResponse ||
          (error.kind == ApiFailureKind.http && error.statusCode != 429);
      if (!canFallback) rethrow;
      return _fetch(
        Uri.parse(
          '${Endpoints.frankfurterApiBaseUrl}/v1/latest'
          '?base=USD&symbols=IDR',
        ),
        _parseV1Rate,
      );
    }
  }

  Future<double> _fetch(
    Uri uri,
    double? Function(Map<String, dynamic>) parser,
  ) async {
    final decoded = await apiGetJson(
      client,
      uri,
      timeout: timeout,
      clock: _clock,
    );
    if (decoded is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Format kurs Frankfurter tidak dikenali.',
      );
    }
    final rate = parser(Map<String, dynamic>.from(decoded));
    if (rate == null || !rate.isFinite || rate <= 0) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Nilai kurs Frankfurter tidak valid.',
      );
    }
    return rate;
  }

  static double? _parseRate(Map<String, dynamic> json) {
    final rate = json['rate'];
    if (rate is num && rate.isFinite && rate > 0) return rate.toDouble();
    return null;
  }

  static double? _parseV1Rate(Map<String, dynamic> json) {
    final rates = json['rates'];
    if (rates is! Map) return null;
    final idr = rates['IDR'];
    if (idr is num && idr.isFinite && idr > 0) return idr.toDouble();
    return null;
  }
}
