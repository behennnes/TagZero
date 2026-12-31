import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/data/seed_catalog.dart';
import 'package:tagzero/main.dart';
import 'package:tagzero/models/app_tab.dart';
import 'package:tagzero/services/link_launcher.dart';
import 'package:tagzero/state/app_controller.dart';

import 'support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 6);

class _NoopLinkLauncher extends LinkLauncher {
  @override
  Future<bool> openExternal(String url) async => true;
}

Future<AppController> _controller() async {
  final prefs = await SharedPreferences.getInstance();
  return AppController(
    prefs: prefs,
    catalog: buildSeedCatalog(nowUtc: fixedNow),
    clock: () => fixedNow,
    nativeBridge: FakeNativeBridge(),
    linkLauncher: _NoopLinkLauncher(),
    credentialStore: FakeCredentialStore(),
  );
}

Future<void> _pump(WidgetTester tester, AppController controller) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(TagZeroApp(controller: controller));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'Akun hanya menampilkan Steam/itch.io; akun lokal lama tersembunyi aman',
    (tester) async {
      final controller = await _controller();
      controller.addLinkedAccount(provider: 'Epic Games', label: 'Epic lama');
      controller.addLinkedAccount(provider: 'GOG', label: 'GOG lama');
      controller.addLinkedAccount(provider: 'Google Play', label: 'Play lama');
      controller.addLinkedAccount(
        provider: 'Unknown Provider',
        label: 'Provider lama',
      );
      controller.addLinkedAccount(provider: 'Manual', label: 'Manual lama');
      await _pump(tester, controller);

      await tester.tap(find.byKey(const Key('nav-akun')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('empty-accounts')), findsOneWidget);
      expect(find.text('Epic lama'), findsNothing);
      expect(find.text('GOG lama'), findsNothing);
      expect(find.text('Play lama'), findsNothing);
      expect(find.text('Provider lama'), findsNothing);
      expect(find.text('Manual lama'), findsNothing);
      expect(find.textContaining('Lokal · Manual'), findsNothing);
      expect(
        find.byKey(const Key('scan-installed-games-button')),
        findsNothing,
      );

      final steam = controller.addLinkedAccount(
        provider: 'Steam',
        label: 'Steam resmi',
      );
      final itch = controller.addLinkedAccount(
        provider: 'itch.io',
        label: 'itch resmi',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('empty-accounts')), findsNothing);
      expect(find.byKey(Key('account-card-${steam.id}')), findsOneWidget);
      expect(find.byKey(Key('account-card-${itch.id}')), findsOneWidget);
      expect(
        find.byKey(Key('account-card-${controller.linkedAccounts.first.id}')),
        findsNothing,
      );
      expect(find.text('Epic lama'), findsNothing);
      expect(find.text('Play lama'), findsNothing);
      expect(find.text('Steam resmi'), findsOneWidget);
      expect(find.text('itch resmi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keranjang mengarah ke tab Akun setelah urutan tab berubah', (
    tester,
  ) async {
    final controller = await _controller();
    final item = controller.catalog.first;
    controller.toggleCart(item);
    await _pump(tester, controller);

    await tester.tap(find.byKey(const Key('cart-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat di Akun'));
    await tester.pumpAndSettle();

    expect(controller.currentTab, AppTab.account);
    expect(find.byKey(const Key('account-scroll')), findsOneWidget);
    expect(find.byKey(const Key('bookmark-scroll')), findsNothing);
  });
}
