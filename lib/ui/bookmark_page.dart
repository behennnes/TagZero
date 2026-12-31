import 'package:material_ui/material_ui.dart';

import '../core/design/app_palette.dart';
import '../core/design/app_theme.dart';
import '../core/formatters.dart';
import '../models/app_tab.dart';
import '../models/bookmark.dart';
import '../models/owned_game.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'widgets/common.dart';
import 'widgets/promo_card.dart';

enum _BookmarkMode { bookmarks, owned }

/// Daftar promo yang disimpan pengguna dan mode "Dimiliki".
///
/// Mode `Bookmark` menampilkan promo tersimpan. Mode `Dimiliki` menggabungkan
/// library akun tersinkron dan koleksi manual, dengan deduplikasi per platform.
class BookmarkPage extends StatefulWidget {
  const BookmarkPage({super.key});

  @override
  State<BookmarkPage> createState() => _BookmarkPageState();
}

class _BookmarkPageState extends State<BookmarkPage> {
  _BookmarkMode _mode = _BookmarkMode.bookmarks;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final ownedMode = _mode == _BookmarkMode.owned;
    final filter = controller.bookmarkFilter;
    final bookmarkEntries = controller.filteredBookmarks;
    final ownedGames = controller.filteredOwnedLibrary;
    final totalOwned = controller.ownedLibrary.length;

    return CustomScrollView(
      key: const Key('bookmark-scroll'),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Bookmark',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineSmall?.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    MonoText(
                      ownedMode
                          ? '$totalOwned dimiliki'
                          : '${controller.bookmarkCount} tersimpan',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  ownedMode
                      ? 'Gabungan library Steam/itch.io yang tersinkron dan '
                            'koleksi manual.'
                      : 'Promo pilihan yang tersimpan lokal dan tetap terbaca '
                            'saat offline.',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                // Segmented Bookmark | Dimiliki.
                Container(
                  height: 40,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.border, width: 1),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _ModeSegment(
                          keys: const <Key>[
                            Key('bookmark-mode-bookmark'),
                            Key('segment-bookmark'),
                            Key('bookmark-segment-bookmark'),
                          ],
                          label: 'Bookmark',
                          icon: Icons.bookmark_border_rounded,
                          selected: !ownedMode,
                          onTap: () =>
                              setState(() => _mode = _BookmarkMode.bookmarks),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Expanded(
                        child: _ModeSegment(
                          keys: const <Key>[
                            Key('bookmark-mode-owned'),
                            Key('segment-owned'),
                            Key('bookmark-segment-owned'),
                          ],
                          label: 'Dimiliki',
                          icon: Icons.check_circle_outline_rounded,
                          selected: ownedMode,
                          onTap: () =>
                              setState(() => _mode = _BookmarkMode.owned),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: SingleChildScrollView(
                    key: const Key('bookmark-filter-list'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        _withOwnedFilterAlias(
                          ownedMode: ownedMode,
                          alias: const Key('owned-filter-all'),
                          child: _FilterChip(
                            key: const Key('bookmark-filter-all'),
                            label: 'Semua',
                            selected: filter == null,
                            onTap: () => controller.setBookmarkFilter(null),
                          ),
                        ),
                        for (final platform in BookmarkPlatform.values)
                          _withOwnedFilterAlias(
                            ownedMode: ownedMode,
                            alias: Key('owned-filter-${platform.name}'),
                            child: _FilterChip(
                              key: Key('bookmark-filter-${platform.name}'),
                              label: platform.label,
                              selected: filter == platform,
                              onTap: () =>
                                  controller.setBookmarkFilter(platform),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (ownedMode)
          ..._buildOwnedSlivers(
            context: context,
            controller: controller,
            games: ownedGames,
            filter: filter,
            totalOwned: totalOwned,
          )
        else
          ..._buildBookmarkSlivers(
            context: context,
            controller: controller,
            entries: bookmarkEntries,
            filter: filter,
          ),
      ],
    );
  }

  List<Widget> _buildBookmarkSlivers({
    required BuildContext context,
    required AppController controller,
    required List<BookmarkEntry> entries,
    required BookmarkPlatform? filter,
  }) {
    if (controller.bookmarks.isEmpty) {
      return <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: EmptyStatePanel(
              key: const Key('empty-bookmarks'),
              icon: Icons.bookmark_border_rounded,
              title: 'Belum ada bookmark',
              message:
                  'Simpan promo dari tab Promo untuk melihatnya di sini. '
                  'Bookmark tetap tersedia saat kamu offline.',
              actions: <Widget>[
                AppButton(
                  key: const Key('bookmark-empty-explore'),
                  label: 'Jelajahi Promo',
                  icon: Icons.local_offer_outlined,
                  variant: AppButtonVariant.primary,
                  onPressed: () => controller.setTab(AppTab.promo),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    if (entries.isEmpty) {
      return <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: EmptyStatePanel(
              key: const Key('empty-bookmark-filter'),
              icon: Icons.filter_alt_off_outlined,
              title: 'Belum ada bookmark ${filter!.label}',
              message:
                  'Tidak ada promo ${filter.label} yang tersimpan. '
                  'Pilih Semua untuk melihat bookmark dari platform lain.',
              actions: <Widget>[
                AppButton(
                  key: const Key('bookmark-empty-reset'),
                  label: 'Tampilkan Semua',
                  icon: Icons.restart_alt_rounded,
                  variant: AppButtonVariant.primary,
                  onPressed: () => controller.setBookmarkFilter(null),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            final entry = entries[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PromoCard(
                key: Key('bookmark-card-${entry.item.id}'),
                item: entry.item,
                showPlatformBadge: filter == null,
                showOwnedAction: true,
                onRemoveBookmark: () {
                  final removed = controller.removeBookmark(entry.item.id);
                  if (!removed) return;
                  showAppSnackBar(
                    context,
                    'Bookmark dihapus.',
                    actionLabel: 'Urungkan',
                    onAction: () => controller.restoreBookmark(entry),
                  );
                },
              ),
            );
          }, childCount: entries.length),
        ),
      ),
    ];
  }

  List<Widget> _buildOwnedSlivers({
    required BuildContext context,
    required AppController controller,
    required List<OwnedGame> games,
    required BookmarkPlatform? filter,
    required int totalOwned,
  }) {
    if (totalOwned == 0) {
      return <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: KeyedSubtree(
              key: const Key('empty-owned-library'),
              child: EmptyStatePanel(
                key: const Key('empty-owned'),
                icon: Icons.check_circle_outline_rounded,
                title: 'Belum ada game dimiliki',
                message:
                    'Sinkronkan akun Steam atau itch.io, atau tandai game '
                    'sebagai dimiliki dari kartu Promo atau Bookmark.',
                actions: <Widget>[
                  AppButton(
                    key: const Key('owned-empty-explore'),
                    label: 'Jelajahi Promo',
                    icon: Icons.local_offer_outlined,
                    variant: AppButtonVariant.primary,
                    onPressed: () => controller.setTab(AppTab.promo),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }
    if (games.isEmpty) {
      return <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            child: KeyedSubtree(
              key: const Key('empty-owned-filter'),
              child: EmptyStatePanel(
                icon: Icons.filter_alt_off_outlined,
                title: 'Belum ada game ${filter!.label}',
                message:
                    'Tidak ada game ${filter.label} di daftar Dimiliki. '
                    'Pilih Semua untuk melihat platform lain.',
                actions: <Widget>[
                  AppButton(
                    key: const Key('owned-empty-reset'),
                    label: 'Tampilkan Semua',
                    icon: Icons.restart_alt_rounded,
                    variant: AppButtonVariant.primary,
                    onPressed: () => controller.setBookmarkFilter(null),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            final game = games[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _OwnedGameCard(
                game: game,
                showPlatformBadge: filter == null,
              ),
            );
          }, childCount: games.length),
        ),
      ),
    ];
  }

  Widget _withOwnedFilterAlias({
    required bool ownedMode,
    required Key alias,
    required Widget child,
  }) {
    if (!ownedMode) return child;
    return KeyedSubtree(key: alias, child: child);
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
    required this.keys,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final List<Key> keys;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget child = Material(
      color: selected ? palette.surfaceElevated : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(
          color: selected ? palette.action : Colors.transparent,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              icon,
              size: 15,
              color: selected ? palette.textPrimary : palette.textSecondary,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.uiFont,
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? palette.textPrimary : palette.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    for (final key in keys.reversed) {
      child = KeyedSubtree(key: key, child: child);
    }
    return child;
  }
}

class _OwnedGameCard extends StatelessWidget {
  const _OwnedGameCard({required this.game, required this.showPlatformBadge});

  final OwnedGame game;
  final bool showPlatformBadge;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final platformLabel = game.platform?.label ?? game.store;
    final manualEntry = game.manualEntry;
    final playtime = game.playtimeMinutes;
    final url = game.gameUrl;

    Widget card = Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border, width: 1),
      ),
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (showPlatformBadge) ...<Widget>[
            KeyedSubtree(
              key: Key('owned-platform-badge-${game.key}'),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceElevated,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: palette.border, width: 1),
                ),
                child: Text(
                  platformLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTheme.uiFont,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                    height: 1.1,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  game.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: palette.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            playtime != null && playtime > 0
                ? '${game.store} · ${Formatters.playtimeHours(playtime)}'
                : game.store,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
          if (url != null && url.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            AppButton(
              key: Key('owned-open-${game.key}'),
              label: 'Buka',
              icon: Icons.open_in_new_rounded,
              compact: true,
              onPressed: () => controller.openExternalUrl(url),
            ),
          ],
          if (manualEntry != null) ...<Widget>[
            const SizedBox(height: 8),
            KeyedSubtree(
              key: Key('owned-delete-${manualEntry.itemId}'),
              child: AppButton(
                key: Key('owned-remove-${manualEntry.itemId}'),
                label: 'Hapus dari Dimiliki',
                icon: Icons.delete_outline_rounded,
                variant: AppButtonVariant.danger,
                expand: true,
                onPressed: () {
                  final removed = controller.removeOwnedEntry(
                    manualEntry.itemId,
                  );
                  if (removed == null) return;
                  showAppSnackBar(
                    context,
                    'Game dihapus dari daftar Dimiliki.',
                    actionLabel: 'Urungkan',
                    onAction: () => controller.restoreOwned(removed),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );

    if (manualEntry != null) {
      card = KeyedSubtree(
        key: Key('owned-card-${manualEntry.itemId}'),
        child: card,
      );
    }
    return KeyedSubtree(key: Key('owned-card-${game.key}'), child: card);
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AppChip(label: label, selected: selected, onTap: onTap),
    );
  }
}
