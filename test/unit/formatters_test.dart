import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/core/formatters.dart';
import 'package:tagzero/models/catalog_item.dart';

CatalogItem _item({
  String id = 'x-1',
  String title = 'Celestial Keep',
  String store = 'Epic Games Store',
  int normal = 189000,
  int sale = 0,
  PromoCategory category = PromoCategory.free,
  DateTime? endsAt,
}) {
  return CatalogItem(
    id: id,
    title: title,
    store: store,
    platforms: const <String>['PC'],
    promoType: 'Full Game',
    category: category,
    description: 'Deskripsi',
    targetUrl: 'https://store.epicgames.com/en-US/free-games',
    normalPriceIdr: normal,
    salePriceIdr: sale,
    startsAtUtc: DateTime.utc(2026, 12, 27, 3),
    endsAtUtc: endsAt,
  );
}

void main() {
  group('Formatters', () {
    test('rupiah memakai titik ribuan tanpa desimal', () {
      expect(Formatters.rupiah(0), 'Rp0');
      expect(Formatters.rupiah(999), 'Rp999');
      expect(Formatters.rupiah(1000), 'Rp1.000');
      expect(Formatters.rupiah(45000), 'Rp45.000');
      expect(Formatters.rupiah(149000), 'Rp149.000');
      expect(Formatters.rupiah(1234567), 'Rp1.234.567');
      expect(Formatters.rupiah(-2500), '-Rp2.500');
    });

    test('diskon diformat dengan tanda minus', () {
      expect(Formatters.discount(0), '0%');
      expect(Formatters.discount(75), '-75%');
      expect(Formatters.discount(100), '-100%');
      expect(Formatters.discount(140), '-100%');
    });

    test('tanggal dan jam dikonversi ke WIB (UTC+7)', () {
      expect(
        Formatters.dateTimeWib(DateTime.utc(2026, 12, 28, 7, 5)),
        '28 Des 2026 14.05 WIB',
      );
      // Melewati tengah malam UTC → tanggal berikutnya di WIB.
      expect(
        Formatters.dateTimeWib(DateTime.utc(2026, 12, 28, 18, 30)),
        '29 Des 2026 01.30 WIB',
      );
      expect(
        Formatters.dateWib(DateTime.utc(2026, 12, 28, 18, 30)),
        '29 Des 2026',
      );
      expect(
        Formatters.timeWib(DateTime.utc(2026, 12, 28, 18, 30)),
        '01.30 WIB',
      );
    });

    test('countdown dan batas urgent < 24 jam', () {
      final now = DateTime.utc(2026, 12, 28, 3);
      expect(Formatters.countdown(null, now), 'Tanpa batas waktu');
      expect(
        Formatters.countdown(now.subtract(const Duration(minutes: 1)), now),
        'Berakhir',
      );
      expect(
        Formatters.countdown(now.add(const Duration(seconds: 20)), now),
        'Kurang dari 1 mnt lagi',
      );
      expect(
        Formatters.countdown(now.add(const Duration(minutes: 45)), now),
        '45 mnt lagi',
      );
      expect(
        Formatters.countdown(
          now.add(const Duration(hours: 5, minutes: 30)),
          now,
        ),
        '5 jam 30 mnt lagi',
      );
      expect(
        Formatters.countdown(now.add(const Duration(hours: 5)), now),
        '5 jam lagi',
      );
      expect(
        Formatters.countdown(now.add(const Duration(hours: 30)), now),
        '1 hari lagi',
      );

      expect(Formatters.isUrgent(null, now), isFalse);
      expect(
        Formatters.isUrgent(now.add(const Duration(hours: 23, minutes: 59)), now),
        isTrue,
      );
      expect(
        Formatters.isUrgent(now.add(const Duration(hours: 24)), now),
        isFalse,
      );
      expect(
        Formatters.isUrgent(now.subtract(const Duration(hours: 1)), now),
        isFalse,
      );
    });

    test('countdown ringkas kartu memakai satuan pendek', () {
      final now = DateTime.utc(2026, 12, 28, 3);
      expect(Formatters.countdownCompact(null, now), 'Tanpa batas');
      expect(
        Formatters.countdownCompact(
          now.subtract(const Duration(minutes: 1)),
          now,
        ),
        'Berakhir',
      );
      expect(
        Formatters.countdownCompact(now.add(const Duration(seconds: 20)), now),
        '<1m',
      );
      expect(
        Formatters.countdownCompact(now.add(const Duration(minutes: 45)), now),
        'Sisa 45m',
      );
      expect(
        Formatters.countdownCompact(
          now.add(const Duration(hours: 17, minutes: 59)),
          now,
        ),
        'Sisa 17j 59m',
      );
      expect(
        Formatters.countdownCompact(now.add(const Duration(hours: 5)), now),
        'Sisa 5j',
      );
      expect(
        Formatters.countdownCompact(now.add(const Duration(hours: 30)), now),
        'Sisa 1 hari',
      );
    });

    test('durasi tunggu Retry-After ramah dibaca', () {
      expect(Formatters.waitDuration(const Duration(seconds: 0)), '0 dtk');
      expect(Formatters.waitDuration(const Duration(seconds: 45)), '45 dtk');
      expect(Formatters.waitDuration(const Duration(seconds: 120)), '2 mnt');
      expect(
        Formatters.waitDuration(const Duration(seconds: 125)),
        '2 mnt 5 dtk',
      );
      expect(Formatters.waitDuration(const Duration(hours: 1)), '1 jam');
      expect(
        Formatters.waitDuration(const Duration(hours: 1, minutes: 5)),
        '1 j 5 mnt',
      );
    });
  });

  group('PromoText', () {
    test('promo gratis dengan batas waktu', () {
      final item = _item(endsAt: DateTime.utc(2026, 12, 28, 22));
      expect(
        PromoText.build(item),
        'Celestial Keep — Epic Games Store/PC\n'
        'Gratis Rp0 (normal Rp189.000)\n'
        'Batas: s.d. 29 Des 2026 05.00 WIB\n'
        'Link: https://store.epicgames.com/en-US/free-games',
      );
    });

    test('promo diskon tanpa batas waktu', () {
      final item = _item(
        title: 'Iron Meridian',
        store: 'Steam',
        normal: 180000,
        sale: 45000,
        category: PromoCategory.sale,
      );
      expect(
        PromoText.build(item),
        'Iron Meridian — Steam/PC\n'
        'Diskon -75% jadi Rp45.000 (normal Rp180.000)\n'
        'Batas: tidak dicantumkan\n'
        'Link: https://store.epicgames.com/en-US/free-games',
      );
    });
  });
}
