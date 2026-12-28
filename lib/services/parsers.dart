import 'dart:io' show HttpDate;

/// Parser header HTTP `Retry-After` (detik integer atau HTTP-date RFC 1123).
abstract final class RetryAfterParser {
  /// Mengembalikan durasi tunggu relatif terhadap [now], atau `null` bila
  /// header kosong/tidak dapat diurai. Nilai di masa lalu menjadi nol.
  static Duration? parse(String? headerValue, {DateTime? now}) {
    if (headerValue == null) return null;
    final raw = headerValue.trim();
    if (raw.isEmpty) return null;

    final seconds = int.tryParse(raw);
    if (seconds != null) {
      return seconds <= 0 ? Duration.zero : Duration(seconds: seconds);
    }

    DateTime? target;
    try {
      target = HttpDate.parse(raw);
    } on Object {
      target = null;
    }
    if (target == null) return null;
    final base = (now ?? DateTime.now()).toUtc();
    final diff = target.toUtc().difference(base);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Waktu absolut kapan permintaan boleh dicoba lagi, atau `null` bila
  /// header tidak ada/tidak valid.
  static DateTime? retryAt(DateTime now, String? headerValue) {
    final wait = parse(headerValue, now: now);
    if (wait == null) return null;
    return now.toUtc().add(wait);
  }
}

/// Parser kurs USD→IDR Frankfurter.
///
/// - v2 (`/v2/rate/usd/idr`): field datar `rate`.
/// - v1 (`/v1/latest?base=USD&symbols=IDR`): fallback `rates["IDR"]`.
abstract final class FrankfurterRateParser {
  static double? parse(Map<String, dynamic> json) {
    final flat = json['rate'];
    if (flat is num && flat.isFinite && flat > 0) return flat.toDouble();
    final rates = json['rates'];
    if (rates is Map) {
      final idr = rates['IDR'];
      if (idr is num && idr.isFinite && idr > 0) return idr.toDouble();
    }
    return null;
  }
}

/// Parameter harga CheapShark yang aman terhadap perilaku API:
///
/// - `lowerPrice` dan `upperPrice` selalu bilangan bulat (tanpa desimal).
/// - API memfilter harga **lebih besar dari** `lowerPrice`. Untuk batas minimum
///   [minPriceIdr], nilai `lowerPrice = ceil(minUsd) - 1` sehingga harga yang
///   tepat sama dengan batas minimum tetap lolos.
/// - Bila batas minimum 0 (atau negatif), `lowerPrice` **tidak dikirim**
///   (tidak pernah menjadi negatif).
/// - `upperPrice >= 50` dianggap tanpa batas oleh CheapShark, jadi nilai
///   maksimum dibatasi ke 50 dan nilai di atas itu dipetakan ke 50.
class CheapSharkQuery {
  CheapSharkQuery({
    required double usdToIdr,
    int minPriceIdr = 0,
    int? maxPriceIdr,
  }) : usdToIdr = usdToIdr,
       minPriceIdr = minPriceIdr,
       maxPriceIdr = maxPriceIdr {
    if (!usdToIdr.isFinite || usdToIdr <= 0) {
      throw ArgumentError.value(usdToIdr, 'usdToIdr', 'harus > 0');
    }
    _lowerPrice = _computeLower(minPriceIdr);
    upperPrice = _computeUpper(maxPriceIdr);
  }

  static const int maxPriceCapUsd = 50;
  static const int maxLowerPrice = 49;

  final double usdToIdr;
  final int minPriceIdr;
  final int? maxPriceIdr;

  /// `null` berarti parameter `lowerPrice` tidak dikirim.
  late final int? _lowerPrice;

  /// Rentang 1..50; nilai 50 berarti tanpa batas atas.
  late final int upperPrice;

  int? get lowerPrice => _lowerPrice;

  int? _computeLower(int minPriceIdr) {
    if (minPriceIdr <= 0) return null;
    final minUsd = minPriceIdr / usdToIdr;
    var lower = minUsd.ceil() - 1;
    if (lower < 0) lower = 0;
    if (lower > maxLowerPrice) lower = maxLowerPrice;
    return lower;
  }

  int _computeUpper(int? maxPriceIdr) {
    if (maxPriceIdr == null) return maxPriceCapUsd;
    final maxUsd = maxPriceIdr / usdToIdr;
    var upper = maxUsd.ceil();
    if (upper < 1) upper = 1;
    if (upper >= maxPriceCapUsd) upper = maxPriceCapUsd;
    return upper;
  }

  /// Semua nilai adalah string bilangan bulat untuk query HTTP.
  Map<String, String> toQueryParameters() {
    return <String, String>{
      if (_lowerPrice != null) 'lowerPrice': '$_lowerPrice',
      'upperPrice': '$upperPrice',
    };
  }
}
