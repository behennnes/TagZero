import '../models/catalog_item.dart';

/// Format angka, tanggal WIB, dan teks promo tanpa bergantung pada `intl`.
abstract final class Formatters {
  static const List<String> _bulan = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  /// Angka ribuan dengan pemisah titik: `1.234`.
  static String number(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    return '${negative ? '-' : ''}$buffer';
  }

  /// Total menit bermain menjadi jam ringkas: `0 jam`, `12,5 jam`.
  static String playtimeHours(int minutes) {
    final safeMinutes = minutes < 0 ? 0 : minutes;
    final hours = safeMinutes / 60;
    var text = hours.toStringAsFixed(1);
    if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
    return '${text.replaceAll('.', ',')} jam';
  }

  /// `Rp1.234.567` (tanpa desimal, tanpa spasi).
  static String rupiah(int amount) {
    final negative = amount < 0;
    final digits = amount.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    return '${negative ? '-' : ''}Rp$buffer';
  }

  /// `-75%` untuk diskon positif.
  static String discount(int percent) {
    if (percent <= 0) return '0%';
    return '-${percent > 100 ? 100 : percent}%';
  }

  /// Waktu dalam WIB (UTC+7): `28 Des 2026 14.05 WIB`.
  static String dateTimeWib(DateTime instant) {
    final wib = instant.toUtc().add(const Duration(hours: 7));
    final day = wib.day.toString().padLeft(2, '0');
    final hour = wib.hour.toString().padLeft(2, '0');
    final minute = wib.minute.toString().padLeft(2, '0');
    return '$day ${_bulan[wib.month - 1]} ${wib.year} $hour.$minute WIB';
  }

  /// Tanggal singkat WIB: `28 Des 2026`.
  static String dateWib(DateTime instant) {
    final wib = instant.toUtc().add(const Duration(hours: 7));
    return '${wib.day.toString().padLeft(2, '0')} ${_bulan[wib.month - 1]} ${wib.year}';
  }

  /// Jam WIB: `14.05 WIB`.
  static String timeWib(DateTime instant) {
    final wib = instant.toUtc().add(const Duration(hours: 7));
    final hour = wib.hour.toString().padLeft(2, '0');
    final minute = wib.minute.toString().padLeft(2, '0');
    return '$hour.$minute WIB';
  }

  /// Sisa waktu ringkas terhadap [nowUtc].
  static String countdown(DateTime? endsAtUtc, DateTime nowUtc) {
    if (endsAtUtc == null) return 'Tanpa batas waktu';
    final diff = endsAtUtc.toUtc().difference(nowUtc.toUtc());
    if (diff <= Duration.zero) return 'Berakhir';
    if (diff.inMinutes < 1) return 'Kurang dari 1 mnt lagi';
    if (diff.inHours < 1) return '${diff.inMinutes} mnt lagi';
    if (diff.inHours < 24) {
      final minutes = diff.inMinutes % 60;
      return minutes == 0
          ? '${diff.inHours} jam lagi'
          : '${diff.inHours} jam $minutes mnt lagi';
    }
    return '${diff.inDays} hari lagi';
  }

  /// Sisa waktu ringkas untuk kartu: `Sisa 17j 59m`, `Sisa 45m`, `Sisa 3 hari`.
  static String countdownCompact(DateTime? endsAtUtc, DateTime nowUtc) {
    if (endsAtUtc == null) return 'Tanpa batas';
    final diff = endsAtUtc.toUtc().difference(nowUtc.toUtc());
    if (diff <= Duration.zero) return 'Berakhir';
    if (diff.inMinutes < 1) return '<1m';
    if (diff.inHours < 1) return 'Sisa ${diff.inMinutes}m';
    if (diff.inHours < 24) {
      final minutes = diff.inMinutes % 60;
      return minutes == 0
          ? 'Sisa ${diff.inHours}j'
          : 'Sisa ${diff.inHours}j ${minutes}m';
    }
    return 'Sisa ${diff.inDays} hari';
  }

  /// Batas waktu < 24 jam (dasar satu-satunya pemakaian aksen urgent).
  static bool isUrgent(DateTime? endsAtUtc, DateTime nowUtc) {
    if (endsAtUtc == null) return false;
    final diff = endsAtUtc.toUtc().difference(nowUtc.toUtc());
    return diff > Duration.zero && diff < const Duration(hours: 24);
  }

  /// Durasi Retry-After yang ramah: `45 dtk`, `2 mnt`, `1 j 5 mnt`.
  static String waitDuration(Duration duration) {
    final seconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    if (seconds < 60) return '$seconds dtk';
    if (seconds < 3600) {
      final minutes = seconds ~/ 60;
      final rest = seconds % 60;
      return rest == 0 ? '$minutes mnt' : '$minutes mnt $rest dtk';
    }
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    return minutes == 0 ? '$hours jam' : '$hours j $minutes mnt';
  }
}

/// Teks promo untuk salin dan bagikan.
abstract final class PromoText {
  /// Baris harga: `Gratis Rp0 (normal Rp149.000)` atau
  /// `Diskon -75% jadi Rp45.000 (normal Rp180.000)`.
  static String priceLine(CatalogItem item) {
    if (item.effectivePriceIdr <= 0) {
      if (item.normalPriceIdr > 0) {
        return 'Gratis Rp0 (normal ${Formatters.rupiah(item.normalPriceIdr)})';
      }
      return 'Gratis Rp0';
    }
    final percent = item.discountPercent;
    if (percent > 0) {
      return 'Diskon ${Formatters.discount(percent)} jadi '
          '${Formatters.rupiah(item.effectivePriceIdr)} '
          '(normal ${Formatters.rupiah(item.normalPriceIdr)})';
    }
    return Formatters.rupiah(item.effectivePriceIdr);
  }

  static String deadlineLine(CatalogItem item) {
    final endsAt = item.endsAtUtc;
    if (endsAt == null) return 'Batas: tidak dicantumkan';
    return 'Batas: s.d. ${Formatters.dateTimeWib(endsAt)}';
  }

  /// Format final:
  /// `Judul — Toko/Platform`
  /// `<baris harga>`
  /// `Batas: ... WIB`
  /// `Link: URL`
  static String build(CatalogItem item) {
    final platforms = item.platforms.isEmpty ? '-' : item.platforms.join('/');
    return <String>[
      '${item.title} — ${item.store}/$platforms',
      priceLine(item),
      deadlineLine(item),
      'Link: ${item.targetUrl}',
    ].join('\n');
  }
}
