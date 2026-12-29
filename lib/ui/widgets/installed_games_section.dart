import 'package:material_ui/material_ui.dart';

import '../../core/design/app_palette.dart';
import '../../services/native_bridge.dart';
import '../../state/app_scope.dart';
import 'common.dart';

/// Pemindaian game Android opsional lewat PackageManager.
///
/// Hanya berjalan setelah tombol ditekan; hasil tidak dikirim ke server dan
/// tidak ikut Backup JSON.
class InstalledGamesSection extends StatefulWidget {
  const InstalledGamesSection({super.key});

  @override
  State<InstalledGamesSection> createState() => _InstalledGamesSectionState();
}

class _InstalledGamesSectionState extends State<InstalledGamesSection> {
  bool _scanning = false;
  List<InstalledGame>? _lastScan;

  Future<void> _scanInstalledGames() async {
    if (_scanning) return;
    final controller = AppScope.read(context);
    setState(() => _scanning = true);
    try {
      final games = await controller.scanInstalledGames();
      if (!mounted) return;
      setState(() => _lastScan = games);
      await showAppBottomSheet<void>(
        context: context,
        builder: (_) => _InstalledGamesSheet(games: games),
      );
    } on NativeScanException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } on Object {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Gagal memindai game di perangkat.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SectionLabel('Game di perangkat'),
        const SizedBox(height: 8),
        Text(
          'Opsional dan hanya berjalan saat kamu menekan tombol. Hasil '
          'pemindaian tidak dikirim ke server dan tidak ikut Backup JSON.',
          style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
        ),
        const SizedBox(height: 8),
        AppButton(
          key: const Key('scan-installed-games-button'),
          label: _scanning ? 'Memindai…' : 'Pindai Game di Perangkat',
          icon: Icons.phone_android_rounded,
          expand: true,
          onPressed: _scanning ? null : _scanInstalledGames,
        ),
        if (_lastScan != null) ...<Widget>[
          const SizedBox(height: 6),
          MonoText(
            '${_lastScan!.length} game terdeteksi pada pemindaian terakhir',
            style: TextStyle(fontSize: 11, color: palette.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _InstalledGamesSheet extends StatelessWidget {
  const _InstalledGamesSheet({required this.games});

  final List<InstalledGame> games;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.82,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SheetHeader(
            title: 'Game di perangkat',
            subtitle: '${games.length} aplikasi berkategori game · hanya lokal',
          ),
          if (games.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Text(
                'Tidak ada aplikasi berkategori game yang terdeteksi '
                'pada perangkat ini.',
                style: textTheme.bodySmall,
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                key: const Key('installed-games-list'),
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                itemCount: games.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, thickness: 1, color: palette.border),
                itemBuilder: (_, index) {
                  final game = games[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          game.appName,
                          style: textTheme.titleMedium?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        MonoText(
                          game.versionName.isEmpty
                              ? game.packageName
                              : '${game.packageName} · ${game.versionName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
