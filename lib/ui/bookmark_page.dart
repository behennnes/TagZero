import 'package:material_ui/material_ui.dart';

import '../core/design/app_palette.dart';
import '../models/app_tab.dart';
import '../models/bookmark.dart';
import '../state/app_scope.dart';
import 'widgets/common.dart';
import 'widgets/promo_card.dart';

/// Daftar promo yang disimpan pengguna, dikelompokkan per platform toko.
class BookmarkPage extends StatelessWidget {
  const BookmarkPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final filter = controller.bookmarkFilter;
    final entries = controller.filteredBookmarks;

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
                      '${controller.bookmarkCount} tersimpan',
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
                  'Promo pilihan yang tersimpan lokal dan tetap terbaca saat offline.',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: SingleChildScrollView(
                    key: const Key('bookmark-filter-list'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        _FilterChip(
                          key: const Key('bookmark-filter-all'),
                          label: 'Semua',
                          selected: filter == null,
                          onTap: () => controller.setBookmarkFilter(null),
                        ),
                        for (final platform in BookmarkPlatform.values)
                          _FilterChip(
                            key: Key('bookmark-filter-${platform.name}'),
                            label: platform.label,
                            selected: filter == platform,
                            onTap: () => controller.setBookmarkFilter(platform),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (controller.bookmarks.isEmpty)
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
          )
        else if (entries.isEmpty)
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
          )
        else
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
      ],
    );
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
