import 'package:material_ui/material_ui.dart';

import '../../core/design/app_palette.dart';
import '../../core/formatters.dart';
import '../../models/account_sync.dart';
import '../../models/user_models.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import 'account_avatar.dart';
import 'account_bits.dart';
import 'common.dart';

class AccountDetailSheet extends StatelessWidget {
  const AccountDetailSheet({
    super.key,
    required this.accountId,
    required this.onEdit,
    required this.onDelete,
  });

  final String accountId;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  LinkedAccount? _findAccount(AppController controller) {
    for (final account in controller.linkedAccounts) {
      if (account.id == accountId) return account;
    }
    return null;
  }

  Future<void> _sync(BuildContext context, AppController controller) async {
    try {
      final result = await controller.syncAccount(accountId);
      if (!context.mounted) return;
      final message = switch (result?.status) {
        AccountSyncStatus.profilePrivate =>
          'Profil privat: detail game tidak dapat dibaca.',
        AccountSyncStatus.failed =>
          'Sinkronisasi gagal. Lihat pesan di detail.',
        AccountSyncStatus.synced => 'Library akun berhasil disinkronkan.',
        null => 'Akun tidak ditemukan.',
      };
      showAppSnackBar(
        context,
        message,
        error: result?.status == AccountSyncStatus.failed,
      );
    } on Object {
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        'Sinkronisasi tidak dapat dijalankan.',
        error: true,
      );
    }
  }

  Future<void> _disconnect(
    BuildContext context,
    AppController controller,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Putus kredensial?',
      message:
          'API key akan dihapus dari penyimpanan aman dan cache sinkronisasi '
          'akun ini dibersihkan. Kartu akun tetap tersimpan.',
      confirmLabel: 'Putus Kredensial',
      destructive: true,
      confirmKey: const Key('confirm-disconnect-credential'),
    );
    if (!confirmed || !context.mounted) return;
    await controller.disconnectCredential(accountId);
    if (!context.mounted) return;
    showAppSnackBar(context, 'Kredensial akun diputus.');
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final account = _findAccount(controller);
    if (account == null) return const SizedBox.shrink();
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final record = controller.syncRecordFor(account.id);
    final connected = controller.isCredentialConnected(account.id);
    final syncing = controller.isSyncingAccount(account.id);
    final title = record?.displayName?.trim().isNotEmpty == true
        ? record!.displayName!
        : account.label;
    final profileUrl = record?.profileUrl;
    final canOpenProfile =
        profileUrl != null && profileUrl.startsWith('https://');
    final statusText = accountStatusText(controller, account, record);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SheetHeader(title: 'Detail akun', subtitle: account.provider),
          Flexible(
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      AccountAvatar(
                        provider: account.provider,
                        imageUrl: record?.avatarUrl,
                        size: 48,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              title,
                              style: textTheme.titleMedium?.copyWith(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (record?.username != null &&
                                record!.username != title) ...<Widget>[
                              const SizedBox(height: 2),
                              MonoText(
                                record.username!,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 7),
                            AccountStatusBadge(
                              key: const Key('account-detail-status'),
                              text: statusText,
                              error: record?.status == AccountSyncStatus.failed,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (record?.message != null &&
                      record!.message!.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: palette.border, width: 1),
                      ),
                      child: Text(
                        record.message!,
                        style: textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: record.status == AccountSyncStatus.failed
                              ? palette.accentDanger
                              : palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  AppButton(
                    key: const Key('account-sync-button'),
                    label: syncing ? 'Menyinkronkan…' : 'Sinkronkan',
                    icon: Icons.sync_rounded,
                    variant: AppButtonVariant.primary,
                    expand: true,
                    onPressed: syncing || !connected
                        ? null
                        : () => _sync(context, controller),
                  ),
                  if (!connected) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      account.supportsApiSync
                          ? 'Hubungkan API key lewat Edit untuk mengaktifkan sinkronisasi.'
                          : 'Provider ini berstatus lokal dan manual.',
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AppButton(
                          key: const Key('account-edit-button'),
                          label: 'Edit',
                          icon: Icons.edit_outlined,
                          expand: true,
                          onPressed: () {
                            Navigator.of(context).pop();
                            onEdit();
                          },
                        ),
                      ),
                      if (canOpenProfile) ...<Widget>[
                        const SizedBox(width: 8),
                        Expanded(
                          child: AppButton(
                            key: const Key('account-open-profile-button'),
                            label: 'Buka Profil',
                            icon: Icons.open_in_new_rounded,
                            expand: true,
                            onPressed: () async {
                              final opened = await controller.openExternalUrl(
                                profileUrl,
                              );
                              if (!context.mounted || opened) return;
                              showAppSnackBar(
                                context,
                                'Tautan profil tidak dapat dibuka.',
                                error: true,
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: palette.border, width: 1),
                    ),
                    child: Column(
                      children: <Widget>[
                        _InfoRow(label: 'Provider', value: account.provider),
                        if (account.identifier != null)
                          _InfoRow(
                            label: 'Identitas',
                            value: account.identifier!,
                            mono: true,
                          ),
                        if (account.note != null)
                          _InfoRow(label: 'Catatan', value: account.note!),
                        _InfoRow(
                          label: 'Ditautkan',
                          value: Formatters.dateWib(account.linkedAtUtc),
                          mono: true,
                        ),
                        _InfoRow(
                          label: 'Kredensial',
                          value: connected ? 'Tersimpan aman' : 'Belum ada',
                          isLast: true,
                        ),
                      ],
                    ),
                  ),
                  if (record != null && record.hasStats) ...<Widget>[
                    const SizedBox(height: 12),
                    AccountStatsSummary(
                      accountId: account.id,
                      provider: account.provider,
                      record: record,
                      keyPrefix: 'account-detail-stat',
                    ),
                  ],
                  if (record != null && record.games.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    SectionLabel(
                      account.provider == 'Steam'
                          ? 'Terlama dimainkan'
                          : 'Library tersinkron',
                    ),
                    const SizedBox(height: 8),
                    _SyncedGamesList(
                      provider: account.provider,
                      record: record,
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (connected) ...<Widget>[
                    AppButton(
                      key: const Key('account-disconnect-button'),
                      label: 'Putus Kredensial',
                      icon: Icons.link_off_rounded,
                      variant: AppButtonVariant.danger,
                      expand: true,
                      onPressed: () => _disconnect(context, controller),
                    ),
                    const SizedBox(height: 8),
                  ],
                  AppButton(
                    key: const Key('account-delete-button'),
                    label: 'Hapus Akun',
                    icon: Icons.delete_outline_rounded,
                    variant: AppButtonVariant.danger,
                    expand: true,
                    onPressed: () {
                      Navigator.of(context).pop();
                      onDelete();
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.mono = false,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool mono;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final style = textTheme.bodySmall?.copyWith(
      fontSize: 12,
      color: palette.textPrimary,
      fontWeight: FontWeight.w600,
    );
    return Container(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: palette.border, width: 1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ),
          Expanded(
            child: mono
                ? MonoText(
                    value,
                    textAlign: TextAlign.right,
                    style: style?.copyWith(fontSize: 11),
                  )
                : Text(value, textAlign: TextAlign.right, style: style),
          ),
        ],
      ),
    );
  }
}

class _SyncedGamesList extends StatelessWidget {
  const _SyncedGamesList({required this.provider, required this.record});

  final String provider;
  final AccountSyncRecord record;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    var games = List<SyncedGame>.of(record.games);
    if (provider == 'Steam') {
      games.sort((a, b) {
        final byTime = (b.playtimeMinutes ?? 0).compareTo(
          a.playtimeMinutes ?? 0,
        );
        return byTime != 0 ? byTime : a.title.compareTo(b.title);
      });
    }
    final limit = provider == 'Steam' ? 5 : 60;
    final visible = games.take(limit).toList(growable: false);
    final remaining = games.length - visible.length;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Column(
        children: <Widget>[
          for (var i = 0; i < visible.length; i++)
            Container(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : Border(top: BorderSide(color: palette.border, width: 1)),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      visible[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (visible[i].playtimeMinutes != null) ...<Widget>[
                    const SizedBox(width: 10),
                    MonoText(
                      Formatters.playtimeHours(visible[i].playtimeMinutes ?? 0),
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (remaining > 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: palette.border, width: 1),
                ),
              ),
              child: Text(
                '+${Formatters.number(remaining)} lainnya',
                style: textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
