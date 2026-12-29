import 'package:material_ui/material_ui.dart';

import '../core/constants.dart';
import '../core/design/app_palette.dart';
import '../core/design/app_theme.dart';
import '../models/account_sync.dart';
import '../models/user_models.dart';
import '../services/native_bridge.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'widgets/account_avatar.dart';
import 'widgets/account_bits.dart';
import 'widgets/account_detail_sheet.dart';
import 'widgets/cart_sheet.dart';
import 'widgets/collection_sheet.dart';
import 'widgets/common.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  bool _scanning = false;
  List<InstalledGame>? _lastScan;

  Future<void> _showForm({String? accountId}) async {
    final controller = AppScope.read(context);
    LinkedAccount? editing;
    if (accountId != null) {
      for (final account in controller.linkedAccounts) {
        if (account.id == accountId) {
          editing = account;
          break;
        }
      }
    }
    final result = await showAppDialog<_AccountFormResult>(
      context: context,
      builder: (_) => _AccountFormDialog(
        account: editing,
        hasCredential:
            editing != null && controller.isCredentialConnected(editing.id),
      ),
    );
    if (result == null || !mounted) return;

    if (editing == null) {
      final account = controller.addLinkedAccount(
        provider: result.provider,
        label: result.label,
        identifier: result.identifier,
        note: result.note,
      );
      if (result.apiKey.isNotEmpty) {
        try {
          await controller.saveCredential(account.id, result.apiKey);
        } on Object {
          if (!mounted) return;
          showAppSnackBar(
            context,
            'Akun ditambahkan, tetapi kredensial aman gagal disimpan.',
            error: true,
          );
          return;
        }
      }
      if (!mounted) return;
      showAppSnackBar(context, 'Akun ${account.provider} ditambahkan.');
      return;
    }

    final updated = await controller.updateLinkedAccount(
      id: editing.id,
      provider: result.provider,
      label: result.label,
      identifier: result.identifier,
      note: result.note,
    );
    if (updated == null || !mounted) return;
    if (result.apiKey.isNotEmpty) {
      try {
        await controller.saveCredential(updated.id, result.apiKey);
      } on Object {
        if (!mounted) return;
        showAppSnackBar(
          context,
          'Akun diperbarui, tetapi kredensial aman gagal disimpan.',
          error: true,
        );
        return;
      }
    }
    if (!mounted) return;
    showAppSnackBar(context, 'Akun ${updated.provider} diperbarui.');
  }

  Future<void> _confirmRemove(String accountId) async {
    final controller = AppScope.read(context);
    LinkedAccount? account;
    for (final item in controller.linkedAccounts) {
      if (item.id == accountId) {
        account = item;
        break;
      }
    }
    if (account == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Hapus akun tertaut?',
      message:
          'Metadata akun "${account.label}" (${account.provider}), API key '
          'tersimpan, dan cache sinkronisasinya akan dihapus dari perangkat ini.',
      confirmLabel: 'Hapus',
      destructive: true,
      confirmKey: const Key('confirm-remove-account'),
    );
    if (!confirmed || !mounted) return;
    await controller.removeLinkedAccount(accountId);
    if (!mounted) return;
    showAppSnackBar(context, 'Akun ${account.provider} dihapus.');
  }

  Future<void> _showDetail(String accountId) async {
    await showAppBottomSheet<void>(
      context: context,
      builder: (_) => AccountDetailSheet(
        accountId: accountId,
        onEdit: () => _showForm(accountId: accountId),
        onDelete: () => _confirmRemove(accountId),
      ),
    );
  }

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
    final controller = AppScope.of(context);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final accounts = controller.linkedAccounts;

    return SingleChildScrollView(
      key: const Key('account-scroll'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
            'Ringkasan wishlist, keranjang, koleksi, dan akun game. '
            'API key hanya tersimpan di penyimpanan aman perangkat.',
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
                onPressed: _showForm,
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
                  'Tambahkan akun secara manual, atau hubungkan API key Steam/'
                  'itch.io untuk menampilkan library tersinkron.',
            )
          else
            for (final account in accounts)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AccountCard(
                  key: Key('account-card-${account.id}'),
                  account: account,
                  controller: controller,
                  onTap: () => _showDetail(account.id),
                ),
              ),
          const SizedBox(height: 8),
          FlatCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: palette.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Epic Games, GOG, dan Google Play saat ini berstatus '
                    'Lokal · Manual — tanpa scraping atau login cookie tidak resmi.',
                    style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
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
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              Icon(
                Icons.lock_outline_rounded,
                size: 14,
                color: palette.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Hanya metadata akun yang tersimpan lokal.',
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'API key tidak pernah diekspor ke Backup JSON. '
                      'Putus kredensial kapan saja dari detail akun.',
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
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
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 11.5),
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
  const _AccountCard({
    super.key,
    required this.account,
    required this.controller,
    required this.onTap,
  });

  final LinkedAccount account;
  final AppController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final record = controller.syncRecordFor(account.id);
    final title = record?.displayName?.trim().isNotEmpty == true
        ? record!.displayName!
        : account.label;
    final statusText = accountStatusText(controller, account, record);
    final subtitle = account.identifier?.trim().isNotEmpty == true
        ? '${account.provider} · ${account.identifier!.trim()}'
        : account.provider;

    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: palette.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  AccountAvatar(
                    provider: account.provider,
                    imageUrl: record?.avatarUrl,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 7),
                        AccountStatusBadge(
                          key: Key('account-status-${account.id}'),
                          text: statusText,
                          error: record?.status == AccountSyncStatus.failed,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 19,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              if (record != null && record.hasStats) ...<Widget>[
                const SizedBox(height: 10),
                AccountStatsSummary(
                  accountId: account.id,
                  provider: account.provider,
                  record: record,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

typedef _AccountFormResult = ({
  String provider,
  String label,
  String identifier,
  String note,
  String apiKey,
});

class _AccountFormDialog extends StatefulWidget {
  const _AccountFormDialog({
    required this.account,
    required this.hasCredential,
  });

  final LinkedAccount? account;
  final bool hasCredential;

  @override
  State<_AccountFormDialog> createState() => _AccountFormDialogState();
}

class _AccountFormDialogState extends State<_AccountFormDialog> {
  late final TextEditingController _labelController;
  late final TextEditingController _identifierController;
  late final TextEditingController _noteController;
  final TextEditingController _apiKeyController = TextEditingController();
  late String _provider;
  bool _showKey = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final account = widget.account;
    _provider = account?.provider ?? LinkedAccount.providers.first;
    _labelController = TextEditingController(text: account?.label ?? '');
    _identifierController = TextEditingController(
      text: account?.identifier ?? '',
    );
    _noteController = TextEditingController(text: account?.note ?? '');
  }

  @override
  void dispose() {
    _labelController.dispose();
    _identifierController.dispose();
    _noteController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  bool get _supportsSync => _provider == 'Steam' || _provider == 'itch.io';

  void _submit() {
    final identifier = _identifierController.text.trim();
    final apiKey = _apiKeyController.text.trim();
    if (_provider == 'Steam' && apiKey.isNotEmpty && identifier.isEmpty) {
      setState(() {
        _error =
            'Isi SteamID64 atau URL profil sebelum menyimpan API key Steam.';
      });
      return;
    }
    Navigator.of(context).pop<_AccountFormResult>((
      provider: _provider,
      label: _labelController.text,
      identifier: identifier,
      note: _noteController.text,
      apiKey: apiKey,
    ));
  }

  Future<void> _openKeyPage() async {
    final controller = AppScope.read(context);
    final url = _provider == 'Steam'
        ? Endpoints.steamApiKeyPage
        : Endpoints.itchApiKeyPage;
    final opened = await controller.openExternalUrl(url);
    if (!mounted || opened) return;
    showAppSnackBar(
      context,
      'Halaman API key tidak dapat dibuka.',
      error: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final isEdit = widget.account != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          isEdit ? 'Edit Akun' : 'Tambah Akun',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Metadata akun tersimpan lokal. Jangan masukkan password ke kolom '
          'mana pun; hanya API key opsional yang disimpan di penyimpanan aman.',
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
                onTap: () => setState(() {
                  _provider = provider;
                  _error = null;
                  _apiKeyController.clear();
                }),
              ),
          ],
        ),
        const SizedBox(height: 14),
        const SectionLabel('Label akun'),
        const SizedBox(height: 8),
        _Field(
          fieldKey: const Key('account-label-field'),
          controller: _labelController,
          hint: 'Contoh: Akun utama',
          maxLength: 40,
        ),
        const SizedBox(height: 12),
        const SectionLabel('Pengidentifikasi / URL Profil (opsional)'),
        const SizedBox(height: 8),
        _Field(
          fieldKey: const Key('account-identifier-field'),
          controller: _identifierController,
          hint: _provider == 'Steam'
              ? 'SteamID64 atau steamcommunity.com/id/nama'
              : 'Username atau URL profil',
          maxLength: 160,
        ),
        const SizedBox(height: 12),
        const SectionLabel('Catatan singkat (opsional)'),
        const SizedBox(height: 8),
        _Field(
          fieldKey: const Key('account-note-field'),
          controller: _noteController,
          hint: 'Contoh: akun utama untuk game indie',
          maxLength: 120,
          maxLines: 2,
        ),
        if (_supportsSync) ...<Widget>[
          const SizedBox(height: 16),
          const SectionLabel('Sinkronisasi API (BYO Key, opsional)'),
          const SizedBox(height: 6),
          Text(
            _provider == 'Steam'
                ? 'SteamID64 atau vanity URL harus publik. Buat API key sendiri '
                      'di steamcommunity.com/dev/apikey.'
                : 'API key itch.io dikirim lewat header Bearer. Buat key di '
                      'pengaturan akun itch.io bagian API keys.',
            style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          _Field(
            fieldKey: const Key('account-api-key-field'),
            controller: _apiKeyController,
            hint: widget.hasCredential
                ? 'Kosongkan untuk mempertahankan key tersimpan'
                : 'Tempel API key di sini',
            maxLength: 200,
            obscure: !_showKey,
            suffix: Semantics(
              button: true,
              label: _showKey ? 'Sembunyikan API key' : 'Tampilkan API key',
              child: GestureDetector(
                key: const Key('account-toggle-key-visibility'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _showKey = !_showKey),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    _showKey
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          if (widget.hasCredential && isEdit) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Kredensial sudah tersimpan. Mengosongkan kolom tidak menghapus '
              'key; gunakan Putus Kredensial di detail akun.',
              style: textTheme.bodySmall?.copyWith(fontSize: 11),
            ),
          ],
          const SizedBox(height: 6),
          AppButton(
            key: const Key('account-open-key-page'),
            label: _provider == 'Steam'
                ? 'Buka halaman API key Steam'
                : 'Buka halaman API key itch.io',
            icon: Icons.open_in_new_rounded,
            variant: AppButtonVariant.ghost,
            compact: true,
            onPressed: _openKeyPage,
          ),
        ],
        if (_error != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: textTheme.bodySmall?.copyWith(
              color: palette.accentDanger,
              fontSize: 11.5,
            ),
          ),
        ],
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

class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.controller,
    required this.hint,
    this.maxLength,
    this.maxLines = 1,
    this.obscure = false,
    this.suffix,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String hint;
  final int? maxLength;
  final int maxLines;
  final bool obscure;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border, width: 1),
      ),
      alignment: Alignment.centerLeft,
      child: TextField(
        key: fieldKey,
        controller: controller,
        maxLength: maxLength,
        maxLines: maxLines,
        obscureText: obscure,
        textInputAction: maxLines > 1
            ? TextInputAction.newline
            : TextInputAction.done,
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
          suffixIcon: suffix,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 36,
            minHeight: 36,
          ),
          hintText: hint,
          hintStyle: TextStyle(
            fontFamily: AppTheme.uiFont,
            fontSize: 13,
            fontWeight: FontWeight.w400,
            color: palette.textSecondary,
          ),
        ),
      ),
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
