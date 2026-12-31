import 'package:material_ui/material_ui.dart';

import '../../core/design/app_palette.dart';
import '../../core/design/app_theme.dart';
import '../../core/formatters.dart';
import '../../models/bookmark.dart';
import '../../models/catalog_item.dart';
import '../../services/ownership_matcher.dart';
import '../../state/app_scope.dart';
import '../promo_actions.dart';
import 'common.dart';

/// Thumbnail 16:9 flat buatan lokal (tanpa jaringan): monogram dan badge sudut.
/// Backdrop gelap tipis pada badge menjaga keterbacaan di atas cover API.
class PromoThumbnail extends StatelessWidget {
  const PromoThumbnail({super.key, required this.item});

  final CatalogItem item;

  static const Color _backdrop = Color(0xB30F1115);
  static const Color _backdropForeground = Color(0xFFE6E9EF);
  static const Color _placeholderBackground = Color(0xFF1D212B);

  int _cacheWidth(BuildContext context) {
    final width =
        MediaQuery.sizeOf(context).width *
        MediaQuery.devicePixelRatioOf(context);
    return width.round().clamp(320, 960);
  }

  Widget _placeholder() {
    return ColoredBox(
      color: _placeholderBackground,
      child: Center(
        child: Text(
          item.monogram,
          style: TextStyle(
            fontFamily: AppTheme.uiFont,
            fontSize: 64,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
            color: _backdropForeground.withValues(alpha: 0.38),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final imageUrl = item.imageUrl;
    final canLoadImage = imageUrl != null && imageUrl.startsWith('https://');
    final urgent = Formatters.isUrgent(item.endsAtUtc, DateTime.now().toUtc());
    final regular = item.isRegularPrice;
    final badgeText = regular
        ? 'HARGA NORMAL'
        : item.isGiveaway
        ? 'GRATIS'
        : Formatters.discount(item.discountPercent);
    // Backdrop badge selalu gelap, jadi warna teks memakai tone terang di tema
    // terang agar kontras tetap terjaga.
    final badgeGreen = palette.brightness == Brightness.dark
        ? palette.accentFree
        : const Color(0xFF34D399);
    final badgeColor = regular ? _backdropForeground : badgeGreen;
    final badgeUrgent = palette.brightness == Brightness.dark
        ? palette.accentUrgent
        : const Color(0xFFFBBF24);
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: palette.surfaceElevated,
          border: Border(bottom: BorderSide(color: palette.border, width: 1)),
        ),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: canLoadImage
                  ? Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      cacheWidth: _cacheWidth(context),
                      gaplessPlayback: true,
                      frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
                        if (wasSynchronouslyLoaded || frame != null) {
                          return child;
                        }
                        return _placeholder();
                      },
                      errorBuilder: (_, _, _) => _placeholder(),
                    )
                  : _placeholder(),
            ),
            Positioned(
              left: 10,
              top: 10,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _ThumbnailBadge(
                    borderColor: regular
                        ? const Color(0x66E6E9EF)
                        : badgeGreen.withValues(alpha: 0.55),
                    child: MonoText(
                      badgeText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                        height: 1.1,
                      ),
                    ),
                  ),
                  if (urgent) ...<Widget>[
                    const SizedBox(width: 6),
                    _ThumbnailBadge(
                      borderColor: badgeUrgent.withValues(alpha: 0.55),
                      child: MonoText(
                        'SEGERA',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: badgeUrgent,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Positioned(
              right: 10,
              top: 10,
              child: _ThumbnailBadge(
                child: MonoText(
                  item.promoType.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _backdropForeground,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThumbnailBadge extends StatelessWidget {
  const _ThumbnailBadge({required this.child, this.borderColor});

  final Widget child;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: PromoThumbnail._backdrop,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: borderColor ?? const Color(0x26E6E9EF),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

/// Kartu promo datar radius 10 border 1px.
class PromoCard extends StatelessWidget {
  const PromoCard({
    super.key,
    required this.item,
    this.showPlatformBadge = false,
    this.onRemoveBookmark,
    this.showOwnedAction = false,
  });

  final CatalogItem item;

  /// Menampilkan badge platform di kartu tab Bookmark saat filter Semua aktif.
  final bool showPlatformBadge;

  /// Bila diisi, kartu menampilkan aksi hapus cepat satu tap (tab Bookmark).
  final VoidCallback? onRemoveBookmark;

  /// Menampilkan aksi Tandai/Batalkan Dimiliki di kartu mode Bookmark.
  final bool showOwnedAction;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final wished = controller.isInWishlist(item.id);
    final bookmarked = controller.isBookmarked(item.id);
    final inCart = controller.isInCart(item.id);
    final ownership = controller.ownershipFor(item);
    final syncedOwned =
        ownership != null && ownership.basis != OwnershipMatchBasis.manual;
    final endsAt = item.endsAtUtc;
    final urgent = Formatters.isUrgent(endsAt, DateTime.now().toUtc());
    final platformLabel =
        BookmarkPlatform.fromStore(item.store)?.label ?? item.store;

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('promo-card-${item.id}'),
          onTap: () => showAppBottomSheet<void>(
            context: context,
            builder: (_) => PromoDetailSheet(item: item),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PromoThumbnail(item: item),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (showPlatformBadge) ...<Widget>[
                      Container(
                        key: Key('bookmark-platform-badge-${item.id}'),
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
                      const SizedBox(height: 8),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                        ),
                        if (ownership != null) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            key: Key('owned-badge-${item.id}'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceElevated,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: palette.border,
                                width: 1,
                              ),
                            ),
                            child: MonoText(
                              ownership.isEstimate
                                  ? 'DIMILIKI · PERKIRAAN'
                                  : 'DIMILIKI',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: palette.textSecondary,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      <String>[item.store, ...item.platforms].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: <Widget>[
                        MonoText(
                          Formatters.rupiah(item.effectivePriceIdr),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: item.isRegularPrice
                                ? palette.textPrimary
                                : palette.accentFree,
                            height: 1.1,
                          ),
                        ),
                        if (!item.isRegularPrice &&
                            item.normalPriceIdr > item.effectivePriceIdr) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: MonoText(
                              Formatters.rupiah(item.normalPriceIdr),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: palette.textSecondary,
                                decoration: TextDecoration.lineThrough,
                                decorationColor: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        if (item.ratingPercent != null) ...<Widget>[
                          Icon(
                            Icons.star_outline_rounded,
                            size: 14,
                            color: palette.textSecondary,
                          ),
                          const SizedBox(width: 3),
                          MonoText(
                            '${item.ratingPercent}%',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: palette.textPrimary,
                            ),
                          ),
                          if (item.reviewCount != null) ...<Widget>[
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '(${item.reviewCount} ulasan)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodySmall?.copyWith(
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ],
                        ],
                        const Spacer(),
                        Icon(
                          endsAt == null
                              ? Icons.all_inclusive_rounded
                              : Icons.schedule_rounded,
                          size: 13,
                          color: urgent
                              ? palette.accentUrgent
                              : palette.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: MonoText(
                            Formatters.countdownCompact(
                              endsAt,
                              DateTime.now().toUtc(),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: urgent
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: urgent
                                  ? palette.accentUrgent
                                  : palette.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        AppButton(
                          key: Key('card-claim-${item.id}'),
                          label: item.isRegularPrice ? 'Lihat' : 'Klaim',
                          icon: Icons.open_in_new_rounded,
                          variant: AppButtonVariant.primary,
                          compact: true,
                          onPressed: () => openPromo(context, item),
                        ),
                        const Spacer(),
                        _CardIconAction(
                          key: Key('card-wishlist-${item.id}'),
                          tooltip: wished
                              ? 'Hapus dari wishlist'
                              : 'Simpan ke wishlist',
                          icon: wished
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          active: wished,
                          onTap: () {
                            final added = controller.toggleWishlist(item);
                            showAppSnackBar(
                              context,
                              added
                                  ? 'Ditambahkan ke wishlist.'
                                  : 'Dihapus dari wishlist.',
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        _CardIconAction(
                          key: Key('card-cart-${item.id}'),
                          tooltip: inCart
                              ? 'Hapus dari keranjang'
                              : 'Tambah ke keranjang',
                          icon: inCart
                              ? Icons.shopping_cart_rounded
                              : Icons.shopping_cart_outlined,
                          active: inCart,
                          onTap: () {
                            final added = controller.toggleCart(item);
                            showAppSnackBar(
                              context,
                              added
                                  ? 'Ditambahkan ke keranjang.'
                                  : 'Dihapus dari keranjang.',
                            );
                          },
                        ),
                        const SizedBox(width: 6),
                        _CardIconAction(
                          key: Key('card-copy-${item.id}'),
                          tooltip: 'Salin teks promo',
                          icon: Icons.copy_rounded,
                          onTap: () => copyPromo(context, item),
                        ),
                        const SizedBox(width: 6),
                        _CardIconAction(
                          key: Key('card-share-${item.id}'),
                          tooltip: 'Bagikan promo',
                          icon: Icons.share_outlined,
                          onTap: () => sharePromo(context, item),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (onRemoveBookmark != null)
                      AppButton(
                        key: Key('card-remove-bookmark-${item.id}'),
                        label: 'Hapus Bookmark',
                        icon: Icons.bookmark_remove_outlined,
                        variant: AppButtonVariant.danger,
                        expand: true,
                        onPressed: onRemoveBookmark,
                      )
                    else
                      AppButton(
                        key: Key('card-bookmark-${item.id}'),
                        label: bookmarked
                            ? 'Hapus Bookmark'
                            : 'Simpan Bookmark',
                        icon: bookmarked
                            ? Icons.bookmark_remove_outlined
                            : Icons.bookmark_add_outlined,
                        expand: true,
                        onPressed: () {
                          final added = controller.toggleBookmark(item);
                          showAppSnackBar(
                            context,
                            added
                                ? 'Ditambahkan ke Bookmark.'
                                : 'Dihapus dari Bookmark.',
                          );
                        },
                      ),
                    if (showOwnedAction) ...[
                      const SizedBox(height: 8),
                      AppButton(
                        key: Key('card-owned-${item.id}'),
                        label: syncedOwned
                            ? 'Sudah Dimiliki'
                            : ownership != null
                            ? 'Batalkan Tandai'
                            : 'Tandai Dimiliki',
                        icon: ownership != null
                            ? Icons.check_circle_rounded
                            : Icons.check_circle_outline_rounded,
                        variant: ownership != null
                            ? AppButtonVariant.primary
                            : AppButtonVariant.secondary,
                        expand: true,
                        onPressed: syncedOwned
                            ? null
                            : () => toggleOwnedWithUndo(context, item),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardIconAction extends StatelessWidget {
  const _CardIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: active ? palette.surfaceElevated : palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(
              color: active ? palette.action : palette.border,
              width: 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(
                icon,
                size: 17,
                color: active ? palette.textPrimary : palette.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lembar detail promo: informasi lengkap dan seluruh aksi.
class PromoDetailSheet extends StatelessWidget {
  const PromoDetailSheet({super.key, required this.item});

  final CatalogItem item;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final wished = controller.isInWishlist(item.id);
    final bookmarked = controller.isBookmarked(item.id);
    final inCart = controller.isInCart(item.id);
    final ownership = controller.ownershipFor(item);
    final syncedOwned =
        ownership != null && ownership.basis != OwnershipMatchBasis.manual;
    final endsAt = item.endsAtUtc;
    final now = DateTime.now().toUtc();
    final urgent = Formatters.isUrgent(endsAt, now);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SheetHeader(
            title: 'Detail promo',
            subtitle:
                '${item.store} · ${item.platforms.join(', ')} · ${item.promoType}',
          ),
          Flexible(
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border, width: 1),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: PromoThumbnail(item: item),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    item.title,
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: <Widget>[
                      MonoText(
                        Formatters.rupiah(item.effectivePriceIdr),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: item.isRegularPrice
                              ? palette.textPrimary
                              : palette.accentFree,
                        ),
                      ),
                      if (!item.isRegularPrice &&
                          item.normalPriceIdr > item.effectivePriceIdr) ...[
                        const SizedBox(width: 10),
                        MonoText(
                          Formatters.rupiah(item.normalPriceIdr),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: palette.textSecondary,
                            decoration: TextDecoration.lineThrough,
                            decorationColor: palette.textSecondary,
                          ),
                        ),
                      ],
                      const Spacer(),
                      if (!item.isRegularPrice && item.discountPercent > 0)
                        MonoText(
                          item.isGiveaway
                              ? 'GRATIS'
                              : Formatters.discount(item.discountPercent),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: palette.accentFree,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: palette.border, width: 1),
                    ),
                    child: Column(
                      children: <Widget>[
                        _DetailRow(
                          label: 'Rating',
                          value: item.ratingPercent == null
                              ? 'Belum ada data'
                              : '${item.ratingPercent}% positif'
                                    '${item.reviewCount == null ? '' : ' · ${item.reviewCount} ulasan'}',
                        ),
                        _DetailRow(
                          label: 'Batas waktu',
                          value: endsAt == null
                              ? 'Tidak dicantumkan'
                              : '${Formatters.dateTimeWib(endsAt)} · '
                                    '${Formatters.countdown(endsAt, now)}',
                          valueColor: urgent ? palette.accentUrgent : null,
                        ),
                        _DetailRow(
                          label: 'Sumber',
                          value: item.source,
                          isLast: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(item.description, style: textTheme.bodyMedium),
                  const SizedBox(height: 16),
                  AppButton(
                    key: const Key('detail-claim'),
                    label: item.isRegularPrice
                        ? 'Lihat di ${item.store}'
                        : 'Klaim di ${item.store}',
                    icon: Icons.open_in_new_rounded,
                    variant: AppButtonVariant.primary,
                    expand: true,
                    onPressed: () => openPromo(context, item),
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    key: const Key('detail-bookmark'),
                    label: bookmarked ? 'Hapus Bookmark' : 'Simpan Bookmark',
                    icon: bookmarked
                        ? Icons.bookmark_remove_outlined
                        : Icons.bookmark_add_outlined,
                    expand: true,
                    onPressed: () {
                      final added = controller.toggleBookmark(item);
                      showAppSnackBar(
                        context,
                        added
                            ? 'Ditambahkan ke Bookmark.'
                            : 'Dihapus dari Bookmark.',
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    key: const Key('detail-owned'),
                    label: syncedOwned
                        ? 'Sudah Dimiliki'
                        : ownership != null
                        ? 'Batalkan Tandai'
                        : 'Tandai Dimiliki',
                    icon: ownership != null
                        ? Icons.check_circle_rounded
                        : Icons.check_circle_outline_rounded,
                    variant: syncedOwned
                        ? AppButtonVariant.secondary
                        : ownership != null
                        ? AppButtonVariant.primary
                        : AppButtonVariant.secondary,
                    expand: true,
                    onPressed: syncedOwned
                        ? null
                        : () => toggleOwnedWithUndo(context, item),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AppButton(
                          key: const Key('detail-wishlist'),
                          label: wished ? 'Di Wishlist' : 'Wishlist',
                          icon: wished
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          variant: wished
                              ? AppButtonVariant.primary
                              : AppButtonVariant.secondary,
                          expand: true,
                          onPressed: () {
                            final added = controller.toggleWishlist(item);
                            showAppSnackBar(
                              context,
                              added
                                  ? 'Ditambahkan ke wishlist.'
                                  : 'Dihapus dari wishlist.',
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppButton(
                          key: const Key('detail-cart'),
                          label: inCart ? 'Di keranjang' : 'Keranjang',
                          icon: inCart
                              ? Icons.shopping_cart_rounded
                              : Icons.shopping_cart_outlined,
                          variant: inCart
                              ? AppButtonVariant.primary
                              : AppButtonVariant.secondary,
                          expand: true,
                          onPressed: () {
                            final added = controller.toggleCart(item);
                            showAppSnackBar(
                              context,
                              added
                                  ? 'Ditambahkan ke keranjang.'
                                  : 'Dihapus dari keranjang.',
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AppButton(
                          key: const Key('detail-copy'),
                          label: 'Salin',
                          icon: Icons.copy_rounded,
                          expand: true,
                          onPressed: () => copyPromo(context, item),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppButton(
                          key: const Key('detail-share'),
                          label: 'Bagikan',
                          icon: Icons.share_outlined,
                          expand: true,
                          onPressed: () => sharePromo(context, item),
                        ),
                      ),
                    ],
                  ),
                  if (ownership != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      ownership.isEstimate
                          ? 'Dimiliki (perkiraan): cocok dengan judul library '
                                '${ownership.provider} yang tersinkron.'
                          : ownership.basis == OwnershipMatchBasis.manual
                          ? 'Sudah ditandai sebagai dimiliki di koleksi lokal.'
                          : 'Cocok dengan library ${ownership.provider} yang tersinkron.',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.isLast = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: EdgeInsets.only(top: isLast ? 0 : 0, bottom: isLast ? 0 : 8),
      margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: palette.border, width: 1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(width: 92, child: Text(label, style: textTheme.bodySmall)),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: textTheme.bodySmall?.copyWith(
                color: valueColor ?? palette.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
