import 'package:material_ui/material_ui.dart';

import '../../core/design/app_palette.dart';
import '../../core/design/app_theme.dart';
import '../../core/formatters.dart';
import '../../models/user_models.dart';
import '../../state/app_scope.dart';
import 'common.dart';

enum CollectionTab { wishlist, owned }

Future<void> showCollectionSheet(
  BuildContext context, {
  CollectionTab initial = CollectionTab.wishlist,
}) {
  return showAppBottomSheet<void>(
    context: context,
    builder: (_) => _CollectionSheet(initial: initial),
  );
}

class _CollectionSheet extends StatefulWidget {
  const _CollectionSheet({required this.initial});

  final CollectionTab initial;

  @override
  State<_CollectionSheet> createState() => _CollectionSheetState();
}

class _CollectionSheetState extends State<_CollectionSheet> {
  late CollectionTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final entries = _tab == CollectionTab.wishlist
        ? controller.wishlist
        : controller.owned;
    final emptyTitle = _tab == CollectionTab.wishlist
        ? 'Wishlist kosong'
        : 'Koleksi masih kosong';
    final emptyMessage = _tab == CollectionTab.wishlist
        ? 'Simpan promo dari kartu katalog untuk melihatnya di sini.'
        : 'Game yang sudah kamu miliki akan tercatat di sini.';

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHeader(
            title: 'Koleksi',
            subtitle: 'Wishlist dan game yang sudah kamu miliki.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Container(
              height: 36,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: palette.border, width: 1),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _CollectionSegment(
                      key: const Key('collection-tab-wishlist'),
                      label: 'Wishlist',
                      selected: _tab == CollectionTab.wishlist,
                      onTap: () =>
                          setState(() => _tab = CollectionTab.wishlist),
                    ),
                  ),
                  Expanded(
                    child: _CollectionSegment(
                      key: const Key('collection-tab-owned'),
                      label: 'Dimiliki',
                      selected: _tab == CollectionTab.owned,
                      onTap: () => setState(() => _tab = CollectionTab.owned),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (entries.isEmpty)
            Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: EmptyStatePanel(
                  key: Key(
                    _tab == CollectionTab.wishlist
                        ? 'collection-empty-wishlist'
                        : 'collection-empty-owned',
                  ),
                  icon: _tab == CollectionTab.wishlist
                      ? Icons.bookmark_border_rounded
                      : Icons.library_books_outlined,
                  title: emptyTitle,
                  message: emptyMessage,
                ),
              ),
            )
          else
            Flexible(
              fit: FlexFit.loose,
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                itemCount: entries.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: palette.border),
                itemBuilder: (itemContext, index) {
                  final entry = entries[index];
                  return _CollectionRow(
                    key: Key('collection-entry-${entry.itemId}'),
                    entry: entry,
                    onRemove: () {
                      if (_tab == CollectionTab.wishlist) {
                        controller.removeWishlistItem(entry.itemId);
                      } else {
                        controller.removeOwnedItem(entry.itemId);
                      }
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CollectionSegment extends StatelessWidget {
  const _CollectionSegment({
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
    final palette = context.palette;
    return Material(
      color: selected ? palette.action : Colors.transparent,
      borderRadius: BorderRadius.circular(5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTheme.uiFont,
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? palette.onAction : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionRow extends StatelessWidget {
  const _CollectionRow({
    super.key,
    required this.entry,
    required this.onRemove,
  });

  final UserGameEntry entry;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  <String>[entry.store, ...entry.platforms].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          MonoText(
            Formatters.rupiah(entry.effectivePriceIdr),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: palette.accentFree,
            ),
          ),
          const SizedBox(width: 4),
          Semantics(
            button: true,
            label: 'Hapus ${entry.title}',
            child: GestureDetector(
              key: Key('collection-remove-${entry.itemId}'),
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(
                  Icons.close_rounded,
                  size: 17,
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
