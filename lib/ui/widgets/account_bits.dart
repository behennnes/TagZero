import 'package:material_ui/material_ui.dart';

import '../../core/design/app_palette.dart';
import '../../core/design/app_theme.dart';
import '../../core/formatters.dart';
import '../../models/account_sync.dart';
import '../../models/user_models.dart';
import '../../state/app_controller.dart';
import 'common.dart';

String accountStatusText(
  AppController controller,
  LinkedAccount account,
  AccountSyncRecord? record,
) {
  if (!account.supportsApiSync) {
    return 'Belum terhubung';
  }
  if (!controller.isCredentialConnected(account.id) || record == null) {
    return 'Belum terhubung';
  }
  switch (record.status) {
    case AccountSyncStatus.synced:
      return 'Tersinkron · ${Formatters.dateTimeWib(record.lastAttemptAtUtc)}';
    case AccountSyncStatus.profilePrivate:
      return 'Profil Privat';
    case AccountSyncStatus.failed:
      return 'Gagal sync';
  }
}

class AccountStatusBadge extends StatelessWidget {
  const AccountStatusBadge({super.key, required this.text, this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTheme.uiFont,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          height: 1.1,
          color: error ? palette.accentDanger : palette.textSecondary,
        ),
      ),
    );
  }
}

class AccountStatsSummary extends StatelessWidget {
  const AccountStatsSummary({
    super.key,
    required this.accountId,
    required this.provider,
    required this.record,
    this.keyPrefix = 'account-stat',
  });

  final String accountId;
  final String provider;
  final AccountSyncRecord record;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (!record.hasStats || record.ownedCount == null) {
      return const SizedBox.shrink();
    }
    final steam = provider == 'Steam';
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: palette.border, width: 1)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _Metric(
              key: Key('$keyPrefix-games-$accountId'),
              label: steam ? 'Game dimiliki' : 'Game / key',
              value: Formatters.number(record.ownedCount!),
            ),
          ),
          if (steam) ...<Widget>[
            Container(
              width: 1,
              height: 26,
              color: palette.border,
              margin: const EdgeInsets.symmetric(horizontal: 12),
            ),
            Expanded(
              child: _Metric(
                key: Key('$keyPrefix-hours-$accountId'),
                label: 'Total jam main',
                value: Formatters.playtimeHours(
                  record.totalPlaytimeMinutes ?? 0,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        MonoText(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(fontSize: 10.5),
        ),
      ],
    );
  }
}
