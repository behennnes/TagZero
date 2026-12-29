import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/design/app_palette.dart';
import '../core/formatters.dart';
import '../services/backup_codec.dart';
import '../services/native_bridge.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'widgets/common.dart';
import 'widgets/installed_games_section.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _exportBackup(
    BuildContext context,
    AppController controller,
  ) async {
    try {
      await controller.exportBackup();
      if (!context.mounted) return;
      showAppSnackBar(context, 'Backup JSON siap dibagikan.');
    } on NativeShareException catch (error) {
      if (!context.mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } on Object {
      if (!context.mounted) return;
      showAppSnackBar(context, 'Backup gagal diekspor.', error: true);
    }
  }

  Future<void> _importBackup(
    BuildContext context,
    AppController controller,
  ) async {
    final BackupData? incoming;
    try {
      incoming = await controller.pickBackup();
    } on BackupException catch (error) {
      if (!context.mounted) return;
      showAppSnackBar(context, error.message, error: true);
      return;
    } on Object {
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        'Berkas backup tidak dapat dibaca.',
        error: true,
      );
      return;
    }
    if (incoming == null || !context.mounted) return;

    final mode = await showAppDialog<BackupApplyMode>(
      context: context,
      builder: (_) => _ImportPreviewDialog(data: incoming!),
    );
    if (mode == null || !context.mounted) return;

    final outcome = await controller.applyBackup(incoming, mode);
    if (!context.mounted) return;
    final summary =
        '${outcome.wishlistCount} wishlist, ${outcome.cartCount} keranjang, '
        '${outcome.ownedCount} koleksi, ${outcome.bookmarkCount} bookmark, '
        '${outcome.accountCount} akun, ${outcome.presetCount} preset';
    showAppSnackBar(
      context,
      mode == BackupApplyMode.merge
          ? 'Backup digabungkan: $summary.'
          : 'Backup ditimpa: $summary.',
    );
  }

  Future<void> _openLink(BuildContext context, String url) async {
    final controller = AppScope.read(context);
    final opened = await controller.openExternalUrl(url);
    if (!context.mounted || opened) return;
    showAppSnackBar(context, 'Tautan tidak dapat dibuka.', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      key: const Key('settings-scroll'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: <Widget>[
        Text(
          'Pengaturan',
          style: textTheme.headlineSmall?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Backup lokal, tampilan, dan atribusi sumber data.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 20),

        // Backup & restore.
        const SectionLabel('Backup & restore'),
        const SizedBox(height: 10),
        FlatCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Ekspor wishlist, keranjang, koleksi, bookmark, akun tertaut '
                '(metadata), filter, dan preset ke JSON schema v1. Kunci API, '
                'token, dan password tidak pernah diekspor.',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: palette.border, width: 1),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.description_outlined,
                      size: 15,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: MonoText(
                        'schema v1 · ${AppInfo.version} · maks. 2 MB',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AppButton(
                key: const Key('export-backup-button'),
                label: 'Ekspor Backup JSON',
                icon: Icons.ios_share_rounded,
                variant: AppButtonVariant.primary,
                expand: true,
                onPressed: () => _exportBackup(context, controller),
              ),
              const SizedBox(height: 8),
              AppButton(
                key: const Key('import-backup-button'),
                label: 'Impor Backup JSON',
                icon: Icons.file_open_outlined,
                expand: true,
                onPressed: () => _importBackup(context, controller),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Scan game Android.
        const InstalledGamesSection(),
        const SizedBox(height: 22),

        // Tampilan.
        const SectionLabel('Tampilan'),
        const SizedBox(height: 10),
        FlatCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            children: <Widget>[
              Icon(
                controller.isDarkMode
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
                size: 20,
                color: palette.textSecondary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Tema gelap',
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tampilan gelap untuk kenyamanan membaca.',
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Transform.scale(
                scale: 0.78,
                alignment: Alignment.centerRight,
                child: Switch(
                  key: const Key('theme-switch'),
                  value: controller.isDarkMode,
                  onChanged: controller.setDarkMode,
                  activeThumbColor: palette.brightness == Brightness.dark
                      ? const Color(0xFFE6E9EF)
                      : palette.brandCream,
                  activeTrackColor: palette.accentFree,
                  inactiveThumbColor: palette.textSecondary,
                  inactiveTrackColor: palette.surfaceElevated,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Tentang & atribusi.
        const SectionLabel('Tentang & atribusi'),
        const SizedBox(height: 10),
        FlatCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              _AttributionTile(
                key: const Key('link-gamerpower'),
                title: 'GamerPower',
                description: 'Sumber promo game & loot gratis.',
                url: Endpoints.gamerPowerAttributionUrl,
                isFirst: true,
                onTap: () =>
                    _openLink(context, Endpoints.gamerPowerAttributionUrl),
              ),
              _AttributionTile(
                key: const Key('link-cheapshark'),
                title: 'CheapShark',
                description: 'Sumber harga diskon & perbandingan toko PC.',
                url: Endpoints.cheapSharkAttributionUrl,
                onTap: () =>
                    _openLink(context, Endpoints.cheapSharkAttributionUrl),
              ),
              _AttributionTile(
                key: const Key('link-frankfurter'),
                title: 'Frankfurter',
                description: 'Kurs referensi USD→IDR dari data ECB.',
                url: Endpoints.frankfurterAttributionUrl,
                onTap: () =>
                    _openLink(context, Endpoints.frankfurterAttributionUrl),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FlatCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: <Widget>[
              const BrandMark(size: 34),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'TagZero',
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Promo game lintas toko, satu tempat.',
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  const SectionLabel('Versi'),
                  const SizedBox(height: 3),
                  MonoText(
                    AppInfo.version,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AttributionTile extends StatelessWidget {
  const _AttributionTile({
    super.key,
    required this.title,
    required this.description,
    required this.url,
    required this.onTap,
    this.isFirst = false,
  });

  final String title;
  final String description;
  final String url;
  final VoidCallback onTap;
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            border: isFirst
                ? null
                : Border(top: BorderSide(color: palette.border, width: 1)),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                    const SizedBox(height: 5),
                    MonoText(
                      url,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.open_in_new_rounded,
                size: 17,
                color: palette.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportPreviewDialog extends StatelessWidget {
  const _ImportPreviewDialog({required this.data});

  final BackupData data;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(
              Icons.file_open_outlined,
              size: 19,
              color: palette.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Impor Backup JSON',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Periksa ringkasan isi berkas sebelum data lokal diubah.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: palette.border, width: 1),
          ),
          child: Column(
            children: <Widget>[
              _ImportRow(label: 'Wishlist', value: '${data.wishlist.length}'),
              _ImportRow(label: 'Keranjang', value: '${data.cart.length}'),
              _ImportRow(
                label: 'Koleksi (owned)',
                value: '${data.owned.length}',
              ),
              _ImportRow(label: 'Bookmark', value: '${data.bookmarks.length}'),
              _ImportRow(
                label: 'Akun tertaut',
                value: '${data.linkedAccounts.length}',
              ),
              _ImportRow(
                label: 'Preset tersimpan',
                value: '${data.presets.length}',
              ),
              _ImportRow(
                label: 'Diekspor',
                value: Formatters.dateTimeWib(data.exportedAtUtc),
                isMono: true,
              ),
              _ImportRow(
                label: 'Versi aplikasi',
                value: data.appVersion,
                isMono: true,
                isLast: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Gabungkan (Merge): data lokal dipertahankan dan digabung dengan '
          'backup. Untuk game dengan itemId sama, entri dengan updatedAtUtc '
          'terbaru dipakai. Akun tertaut dan preset dengan id sama tetap '
          'memakai milik lokal. Filter dan urutan lokal tidak berubah.',
          style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
        ),
        const SizedBox(height: 4),
        Text(
          'Timpa Semua (Replace): seluruh wishlist, keranjang, koleksi, '
          'bookmark, akun tertaut, preset, filter, dan urutan diganti dengan '
          'isi backup. '
          'Seluruh API key tersimpan dan cache sinkronisasi akun di perangkat '
          'ini juga akan ikut dibersihkan.',
          style: textTheme.bodySmall?.copyWith(
            fontSize: 11.5,
            color: palette.accentDanger,
          ),
        ),
        const SizedBox(height: 10),
        AppButton(
          key: const Key('import-merge'),
          label: 'Gabungkan (Merge)',
          icon: Icons.merge_type_rounded,
          variant: AppButtonVariant.primary,
          expand: true,
          onPressed: () => Navigator.of(context).pop(BackupApplyMode.merge),
        ),
        const SizedBox(height: 6),
        AppButton(
          key: const Key('import-replace'),
          label: 'Timpa Semua (Replace)',
          icon: Icons.swap_horiz_rounded,
          variant: AppButtonVariant.danger,
          expand: true,
          onPressed: () => Navigator.of(context).pop(BackupApplyMode.replace),
        ),
        const SizedBox(height: 6),
        AppButton(
          key: const Key('import-cancel'),
          label: 'Batal',
          variant: AppButtonVariant.ghost,
          expand: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _ImportRow extends StatelessWidget {
  const _ImportRow({
    required this.label,
    required this.value,
    this.isMono = false,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isMono;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 5),
      margin: EdgeInsets.only(bottom: isLast ? 0 : 5),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: palette.border, width: 1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
          const SizedBox(width: 10),
          if (isMono)
            Flexible(
              child: MonoText(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            )
          else
            MonoText(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
        ],
      ),
    );
  }
}
