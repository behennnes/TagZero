import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/data/seed_catalog.dart';
import 'package:tagzero/main.dart';
import 'package:tagzero/models/account_sync.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/filter_preset.dart';
import 'package:tagzero/models/filter_state.dart';
import 'package:tagzero/models/user_models.dart';
import 'package:tagzero/services/account_sync_service.dart';
import 'package:tagzero/services/backup_codec.dart';
import 'package:tagzero/services/backup_file_picker.dart';
import 'package:tagzero/services/link_launcher.dart';
import 'package:tagzero/services/native_bridge.dart';
import 'package:tagzero/state/app_controller.dart';

import 'support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 6);

class _NoopLinkLauncher extends LinkLauncher {
  final List<String> opened = <String>[];

  @override
  Future<bool> openExternal(String url) async {
    opened.add(url);
    return true;
  }
}

class _FakePicker extends BackupFilePicker {
  _FakePicker(this.file);

  final PickedBackupFile file;

  @override
  Future<PickedBackupFile?> pick() async => file;
}

Future<AppController> _controller({
  required FakeCredentialStore store,
  AccountSyncService? syncService,
  NativeBridge? nativeBridge,
  BackupFilePicker? picker,
}) async {
  final prefs = await SharedPreferences.getInstance();
  return AppController(
    prefs: prefs,
    catalog: buildSeedCatalog(nowUtc: fixedNow),
    clock: () => fixedNow,
    nativeBridge: nativeBridge ?? FakeScanNativeBridge(),
    linkLauncher: _NoopLinkLauncher(),
    filePicker: picker ?? const BackupFilePicker(),
    credentialStore: store,
    accountSyncService: syncService,
  );
}

Future<void> _pump(WidgetTester tester, AppController controller) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(TagZeroApp(controller: controller));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('nav-akun')));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'Tambah, sinkronkan, edit tanpa hapus key, putus kredensial, lalu hapus',
    (tester) async {
      final store = FakeCredentialStore();
      final syncService = StubAccountSyncService((account) async {
        return AccountSyncRecord(
          provider: 'Steam',
          status: AccountSyncStatus.synced,
          lastAttemptAtUtc: fixedNow,
          lastSuccessAtUtc: fixedNow,
          displayName: 'Nama Hasil Sync',
          ownedCount: 2,
          totalPlaytimeMinutes: 210,
          games: const <SyncedGame>[
            SyncedGame(
              id: 'steam-10',
              title: 'Game Pertama',
              playtimeMinutes: 120,
              steamAppId: 10,
            ),
            SyncedGame(
              id: 'steam-20',
              title: 'Game Kedua',
              playtimeMinutes: 90,
              steamAppId: 20,
            ),
          ],
        );
      });
      final controller = await _controller(
        store: store,
        syncService: syncService,
      );
      await _pump(tester, controller);

      await tester.tap(find.byKey(const Key('add-account-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('account-label-field')),
        'Steam Utama',
      );
      await tester.enterText(
        find.byKey(const Key('account-identifier-field')),
        '76561198000000000',
      );
      await tester.enterText(
        find.byKey(const Key('account-note-field')),
        'akun harian',
      );
      final keyField = find.byKey(const Key('account-api-key-field'));
      await tester.ensureVisible(keyField);
      await tester.pumpAndSettle();
      await tester.enterText(keyField, 'SECRET-WIDGET');
      final saveButton = find.byKey(const Key('account-save-confirm'));
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      final account = controller.linkedAccounts.single;
      expect(account.identifier, '76561198000000000');
      expect(account.note, 'akun harian');
      expect(store.values[account.id], 'SECRET-WIDGET');
      expect(find.text('SECRET-WIDGET'), findsNothing);
      expect(find.text('Steam Utama'), findsOneWidget);
      expect(find.text('Belum terhubung'), findsOneWidget);
      expect(find.text('Lokal · Manual'), findsNothing);

      // Sinkronkan lewat sheet detail.
      await tester.tap(find.byKey(Key('account-card-${account.id}')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const Key('account-sync-button')));
      expect(
        controller.syncRecordFor(account.id)?.displayName,
        'Nama Hasil Sync',
      );
      expect(
        find.byKey(Key('account-detail-stat-games-${account.id}')),
        findsOneWidget,
      );
      expect(find.text('3,5 jam'), findsWidgets);
      await tester.tap(find.byKey(const Key('sheet-close')));
      await tester.pumpAndSettle();
      expect(find.text('Nama Hasil Sync'), findsOneWidget);
      expect(find.textContaining('Tersinkron'), findsOneWidget);
      expect(find.text('3,5 jam'), findsOneWidget);
      expect(
        find.byKey(Key('account-stat-games-${account.id}')),
        findsOneWidget,
      );

      // Edit membiarkan field key kosong: key lama tetap tersimpan.
      await tester.tap(find.byKey(Key('account-card-${account.id}')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const Key('account-edit-button')));
      final apiKeyField = tester.widget<TextField>(
        find.byKey(const Key('account-api-key-field')),
      );
      expect(apiKeyField.controller?.text, isEmpty);
      await tester.enterText(
        find.byKey(const Key('account-label-field')),
        'Steam Diubah',
      );
      await _tapVisible(tester, find.byKey(const Key('account-save-confirm')));
      expect(controller.linkedAccounts.single.label, 'Steam Diubah');
      expect(store.values[account.id], 'SECRET-WIDGET');

      // Putus kredensial: kartu tetap, key & cache hilang.
      await tester.tap(find.byKey(Key('account-card-${account.id}')));
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const Key('account-disconnect-button')),
      );
      expect(
        find.byKey(const Key('confirm-disconnect-credential')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('confirm-disconnect-credential')));
      await tester.pumpAndSettle();
      expect(store.values, isEmpty);
      expect(controller.linkedAccounts, hasLength(1));
      expect(controller.syncRecordFor(account.id), isNull);
      await tester.tap(find.byKey(const Key('sheet-close')));
      await tester.pumpAndSettle();
      expect(find.text('Steam Diubah'), findsOneWidget);
      expect(find.text('Belum terhubung'), findsOneWidget);
      expect(find.text('Lokal · Manual'), findsNothing);
      expect(find.byKey(Key('account-stat-games-${account.id}')), findsNothing);

      // Hapus lewat detail + konfirmasi.
      await tester.tap(find.byKey(Key('account-card-${account.id}')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const Key('account-delete-button')));
      expect(find.byKey(const Key('confirm-remove-account')), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-remove-account')));
      await tester.pumpAndSettle();
      expect(controller.linkedAccounts, isEmpty);
      expect(find.byKey(const Key('empty-accounts')), findsOneWidget);
    },
  );

  testWidgets(
    'pemindaian game opt-in ada di Pengaturan dan berjalan saat ditekan',
    (tester) async {
      final store = FakeCredentialStore();
      final native = FakeScanNativeBridge(
        games: const <InstalledGame>[
          InstalledGame(
            appName: 'Game Android',
            packageName: 'com.contoh.game',
            versionName: '1.2.3',
          ),
        ],
      );
      final controller = await _controller(store: store, nativeBridge: native);
      await _pump(tester, controller);

      // Tab Akun sudah tidak memuat kontrol scan.
      expect(
        find.byKey(const Key('scan-installed-games-button')),
        findsNothing,
      );
      expect(find.text('Game di perangkat'), findsNothing);

      await tester.tap(find.byKey(const Key('nav-pengaturan')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('scan-installed-games-button')),
        findsOneWidget,
      );
      expect(native.scanCalls, 0);

      await _tapVisible(
        tester,
        find.byKey(const Key('scan-installed-games-button')),
      );
      expect(native.scanCalls, 1);
      expect(find.text('Game di perangkat'), findsOneWidget);
      expect(find.text('Game Android'), findsOneWidget);
      expect(find.text('com.contoh.game · 1.2.3'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(StorageKeys.accountSyncCache), isNull);
    },
  );

  testWidgets('preview Replace memperingatkan API key dan cache dibersihkan', (
    tester,
  ) async {
    final empty = BackupData(
      exportedAtUtc: fixedNow,
      appVersion: AppInfo.version,
      wishlist: const <UserGameEntry>[],
      cart: const <UserGameEntry>[],
      owned: const <UserGameEntry>[],
      linkedAccounts: const <LinkedAccount>[],
      filters: <PromoCategory, FilterState>{
        for (final category in PromoCategory.values)
          category: FilterState.empty(),
      },
      sorts: <PromoCategory, SortOption>{
        for (final category in PromoCategory.values)
          category: SortOption.defaultFor(category),
      },
      presets: const <FilterPreset>[],
    );
    final encoded = utf8.encode(BackupCodec.encode(empty));
    final picker = _FakePicker(
      PickedBackupFile(
        name: 'backup.json',
        bytes: encoded,
        size: encoded.length,
      ),
    );
    final controller = await _controller(
      store: FakeCredentialStore(),
      picker: picker,
    );
    await _pump(tester, controller);
    await tester.tap(find.byKey(const Key('nav-pengaturan')));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const Key('import-backup-button')));
    expect(
      find.textContaining(
        'Seluruh API key tersimpan dan cache sinkronisasi akun',
      ),
      findsOneWidget,
    );
  });
}
