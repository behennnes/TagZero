import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/services/native_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(AppInfo.nativeChannel);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'scanInstalledGames memanggil channel dan mem-parse tiga field',
    () async {
      MethodCall? received;
      messenger.setMockMethodCallHandler(channel, (call) async {
        received = call;
        return <Object?>[
          <String, Object?>{
            'appName': 'Game Android',
            'packageName': 'com.contoh.game',
            'versionName': '1.2.3',
            'extra': 'diabaikan',
          },
          <String, Object?>{'appName': 'tanpa package'},
        ];
      });

      final games = await NativeBridge().scanInstalledGames();

      expect(received?.method, 'scanInstalledGames');
      expect(games, hasLength(1));
      expect(games.single.appName, 'Game Android');
      expect(games.single.packageName, 'com.contoh.game');
      expect(games.single.versionName, '1.2.3');
    },
  );

  test('PlatformException dipetakan ke NativeScanException', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'SCAN_FAILED', message: 'Gagal query');
    });

    expect(
      () => NativeBridge().scanInstalledGames(),
      throwsA(
        isA<NativeScanException>().having(
          (error) => error.message,
          'message',
          'Gagal query',
        ),
      ),
    );
  });
}
