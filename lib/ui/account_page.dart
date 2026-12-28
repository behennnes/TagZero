import 'package:material_ui/material_ui.dart';

import '../core/design/app_palette.dart';
import '../core/design/app_theme.dart';
import '../core/formatters.dart';
import '../models/user_models.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'widgets/cart_sheet.dart';
import 'widgets/collection_sheet.dart';
import 'widgets/common.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  Future<void> _showAddAccountDialog(
    BuildContext context,
    AppController controller,
  ) async {
    final result = await showAppDialog<({String provider, String label})>(
      context: context,
      builder: (_) => const _AddAccountDialog(),
    );
    if (result == null || !context.mounted) return;
    final account = controller.addLinkedAccount(
      provider: result.provider,
      label: result.label,
    );
    showAppSnackBar(context, 'Akun ${account.provider} ditambahkan.');
  }

  Future<void> _confirmRemoveAccount(
    BuildContext context,
    AppController controller,
    LinkedAccount account,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Hapus akun tertaut?',
      message:
          'Metadata akun "${account.label}" (${account.provider}) akan dihapus dari perangkat ini.',
      confirmLabel: 'Hapus',
      destructive: true,
      confirmKey: const Key('confirm-remove-account'),
    );
    if (!confirmed || !context.mounted) return;
    controller.removeLinkedAccount(account.id);
    showAppSnackBar(context, 'Akun ${account.provider} dihapus.');
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final accounts = controller.linkedAccounts;

    return ListView(
      key: const Key('account-scroll'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: <Widget>[
        Text(
          'Akun',
          style: textTheme.headlineSmall?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Ringkasan wishlist, keranjang, koleksi, dan metadata akun. '
          'Semua data tersimpan lokal di perangkat ini.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: _StatTile(
                key: const Key('stat-wishlist'),
                label: 'Wishlist',
                value: '${controller.wishlist.length}',
                onTap: () => showCollectionSheet(
                  context,
                  initial: CollectionTab.wishlist,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(
                key: const Key('stat-cart'),
                label: 'Keranjang',
                value: '${controller.cart.length}',
                onTap: () => showCartSheet(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatTile(
                key: const Key('stat-owned'),
                label: 'Koleksi',
                value: '${controller.owned.length}',
                onTap: () => showCollectionSheet(
                  context,
                  initial: CollectionTab.owned,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Row(
          children: <Widget>[
            const Expanded(child: SectionLabel('Akun tertaut')),
            AppButton(
              key: const Key('add-account-button'),
              label: 'Tambah Akun',
              icon: Icons.add_rounded,
              compact: true,
              onPressed: () => _showAddAccountDialog(context, controller),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (accounts.isEmpty)
          const EmptyStatePanel(
            key: Key('empty-accounts'),
            icon: Icons.person_add_alt_1_outlined,
            title: 'Belum ada akun tertaut',
            message:
                'Tambahkan metadata akun secara manual untuk mencatat toko '
                'atau platform yang kamu pakai.',
          )
        else
          for (final account in accounts)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AccountCard(
                key: Key('account-card-${account.id}'),
                account: account,
                onRemove: () =>
                    _confirmRemoveAccount(context, controller, account),
              ),
            ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Icon(
              Icons.lock_outline_rounded,
              size: 14,
              color: palette.textSecondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Hanya metadata akun yang tersimpan lokal.',
                style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      label: 'Buka $label',
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: palette.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MonoText(
                  value,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({super.key, required this.account, required this.onRemove});

  final LinkedAccount account;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return FlatCard(
      padding: const EdgeInsets.all(13),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.surfaceElevated,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: palette.border, width: 1),
            ),
            child: Text(
              account.provider.isEmpty
                  ? '?'
                  : account.provider.substring(0, 1).toUpperCase(),
              style: TextStyle(
                fontFamily: AppTheme.uiFont,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  account.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                MonoText(
                  '${account.provider} · ${Formatters.dateWib(account.linkedAtUtc)}',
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
          Semantics(
            button: true,
            label: 'Hapus akun ${account.label}',
            child: GestureDetector(
              key: Key('remove-account-${account.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddAccountDialog extends StatefulWidget {
  const _AddAccountDialog();

  @override
  State<_AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends State<_AddAccountDialog> {
  final TextEditingController _labelController = TextEditingController();
  String _provider = LinkedAccount.providers.first;

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((provider: _provider, label: _labelController.text));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Tambah Akun',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Simpan metadata akun secara manual. Jangan pernah memasukkan '
          'password atau token ke kolom label.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        const SectionLabel('Provider'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final provider in LinkedAccount.providers)
              AppChip(
                key: Key('account-provider-$provider'),
                label: provider,
                dense: true,
                selected: _provider == provider,
                onTap: () => setState(() => _provider = provider),
              ),
          ],
        ),
        const SizedBox(height: 14),
        const SectionLabel('Label akun'),
        const SizedBox(height: 8),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: palette.border, width: 1),
          ),
          alignment: Alignment.centerLeft,
          child: TextField(
            key: const Key('account-label-field'),
            controller: _labelController,
            maxLength: 40,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            style: TextStyle(
              fontFamily: AppTheme.uiFont,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
            decoration: InputDecoration(
              isDense: true,
              counterText: '',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              hintText: 'Contoh: Akun utama',
              hintStyle: TextStyle(
                fontFamily: AppTheme.uiFont,
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
                color: palette.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            AppButton(
              label: 'Batal',
              variant: AppButtonVariant.ghost,
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 8),
            AppButton(
              key: const Key('account-save-confirm'),
              label: 'Simpan',
              variant: AppButtonVariant.primary,
              onPressed: _submit,
            ),
          ],
        ),
      ],
    );
  }
}
