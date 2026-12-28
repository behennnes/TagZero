import 'package:material_ui/material_ui.dart';

import '../core/design/app_palette.dart';
import '../core/design/app_theme.dart';
import '../core/formatters.dart';
import '../models/catalog_item.dart';
import '../models/filter_preset.dart';
import '../models/filter_state.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import 'widgets/cart_sheet.dart';
import 'widgets/common.dart';
import 'widgets/filter_sheet.dart';
import 'widgets/promo_card.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  AppController? _controller;
  PromoCategory? _lastCategory;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.read(context);
    if (_controller != controller) {
      _controller?.removeListener(_onControllerChanged);
      _controller = controller;
      controller.addListener(_onControllerChanged);
      _lastCategory = controller.category;
    }
    _syncSearchText(controller);
  }

  @override
  void dispose() {
    _controller?.removeListener(_onControllerChanged);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    _syncSearchText(controller);
    if (_lastCategory != controller.category) {
      _lastCategory = controller.category;
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
    }
  }

  void _syncSearchText(AppController controller) {
    final query = controller.currentFilter.query;
    if (_searchController.text == query) return;
    _searchController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
  }

  Future<void> _openFilterSheet(
    BuildContext context,
    AppController controller,
  ) async {
    final result = await showFilterSheet(
      context,
      category: controller.category,
      initial: controller.currentFilter,
    );
    if (result == null || !context.mounted) return;
    controller.applyFilterState(result);
  }

  Future<void> _showSortSheet(
    BuildContext context,
    AppController controller,
  ) async {
    await showAppBottomSheet<void>(
      context: context,
      builder: (_) => _SortSheet(controller: controller),
    );
  }

  Future<void> _confirmDeletePreset(
    BuildContext context,
    AppController controller,
    FilterPreset preset,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Hapus preset?',
      message:
          'Preset "${preset.name}" akan dihapus dari daftar. Filter yang sedang aktif tidak berubah.',
      confirmLabel: 'Hapus',
      destructive: true,
      confirmKey: const Key('confirm-delete-preset'),
    );
    if (!confirmed || !context.mounted) return;
    controller.deletePreset(preset.id);
    showAppSnackBar(context, 'Preset "${preset.name}" dihapus.');
  }

  Future<void> _showSavePresetDialog(
    BuildContext context,
    AppController controller,
  ) async {
    final name = await showAppDialog<String>(
      context: context,
      builder: (_) => const _SavePresetDialog(),
    );
    if (name == null || !context.mounted) return;
    final preset = controller.savePreset(name);
    showAppSnackBar(context, 'Preset "${preset.name}" disimpan.');
  }

  void _goToPage(AppController controller, int page) {
    controller.setPage(page);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final filter = controller.currentFilter;
    final failure = controller.failure;
    final total = controller.totalFiltered;
    final totalPages = controller.totalPages;
    final page = controller.safePage;
    final items = controller.pagedItems;

    return CustomScrollView(
      key: const Key('catalog-scroll'),
      controller: _scrollController,
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Baris merek + keranjang.
                Row(
                  children: <Widget>[
                    const BrandMark(size: 28),
                    const SizedBox(width: 10),
                    Text(
                      'TagZero',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const Spacer(),
                    AppButton(
                      key: const Key('cart-button'),
                      label: controller.cart.isEmpty
                          ? 'Keranjang'
                          : 'Keranjang ${controller.cart.length}',
                      icon: Icons.shopping_cart_outlined,
                      compact: true,
                      onPressed: () => showCartSheet(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Segmented switch Gratis | Diskon.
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
                      for (final category in PromoCategory.values)
                        Expanded(
                          child: _SegmentButton(
                            key: Key('segment-${category.id}'),
                            label: category.label,
                            selected: controller.category == category,
                            onTap: () => controller.setCategory(category),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // Baris preset (satu baris, scroll horizontal).
                if (controller.presets.isNotEmpty)
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: controller.presets.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (itemContext, index) {
                        final preset = controller.presets[index];
                        final active =
                            controller.category == preset.category &&
                            controller.currentFilter == preset.filterState &&
                            controller.currentSort == preset.sortOption;
                        return Semantics(
                          hint: 'Tekan lama untuk menghapus preset',
                          child: AppChip(
                            key: Key('preset-${preset.id}'),
                            label: preset.name,
                            selected: active,
                            onTap: () => controller.applyPreset(preset.id),
                            onLongPress: () => _confirmDeletePreset(
                              context,
                              controller,
                              preset,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (controller.hasActiveFilter) ...<Widget>[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton(
                      key: const Key('save-filter-button'),
                      label: 'Simpan Filter',
                      icon: Icons.bookmark_add_outlined,
                      compact: true,
                      onPressed: () =>
                          _showSavePresetDialog(context, controller),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                // Pencarian + toggle Persis.
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Container(
                        height: 42,
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: palette.border, width: 1),
                        ),
                        child: Row(
                          children: <Widget>[
                            const SizedBox(width: 10),
                            Icon(
                              Icons.search_rounded,
                              size: 18,
                              color: palette.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                key: const Key('search-field'),
                                controller: _searchController,
                                onChanged: (value) {
                                  final current = AppScope.read(context);
                                  if (current.currentFilter.query != value) {
                                    current.setQuery(value);
                                  }
                                },
                                textInputAction: TextInputAction.search,
                                maxLines: 1,
                                style: TextStyle(
                                  fontFamily: AppTheme.uiFont,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: palette.textPrimary,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                  hintText: 'Cari judul atau toko',
                                  hintStyle: TextStyle(
                                    fontFamily: AppTheme.uiFont,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w400,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                            if (_searchController.text.isNotEmpty)
                              Semantics(
                                button: true,
                                label: 'Hapus pencarian',
                                child: GestureDetector(
                                  key: const Key('search-clear'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    _searchController.clear();
                                    AppScope.read(context).setQuery('');
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            Tooltip(
                              message: 'Persis: cocokkan kata utuh',
                              child: Semantics(
                                button: true,
                                selected: filter.exact,
                                label: 'Persis',
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: Material(
                                    color: filter.exact
                                        ? palette.accentFree.withValues(
                                            alpha: 0.16,
                                          )
                                        : Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(4),
                                      side: BorderSide(
                                        color: filter.exact
                                            ? palette.accentFree.withValues(
                                                alpha: 0.65,
                                              )
                                            : Colors.transparent,
                                        width: 1,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      key: const Key('exact-toggle'),
                                      onTap: () =>
                                          controller.setExact(!filter.exact),
                                      child: SizedBox(
                                        width: 28,
                                        height: 28,
                                        child: Icon(
                                          Icons.text_fields_rounded,
                                          size: 16,
                                          color: filter.exact
                                              ? palette.accentFree
                                              : palette.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Chip platform (satu baris) + tombol Filter.
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: <Widget>[
                            for (final platform in FilterOptions.platforms)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: AppChip(
                                  key: Key('platform-chip-$platform'),
                                  label: platform,
                                  selected: filter.platforms.contains(platform),
                                  onTap: () =>
                                      controller.togglePlatform(platform),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      key: const Key('filter-button'),
                      label: controller.sheetFilterCount > 0
                          ? 'Filter ${controller.sheetFilterCount}'
                          : 'Filter',
                      icon: Icons.tune_rounded,
                      compact: true,
                      variant: controller.sheetFilterCount > 0
                          ? AppButtonVariant.primary
                          : AppButtonVariant.secondary,
                      onPressed: () => _openFilterSheet(context, controller),
                    ),
                  ],
                ),
                if (controller.hasAnyCatalogAdjustment) ...<Widget>[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 34,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: <Widget>[
                          ..._buildActiveChips(
                            context,
                            controller,
                            filter,
                          ),
                          AppChip(
                            key: const Key('reset-all-chip'),
                            label: 'Reset Semua',
                            leading: Icons.restart_alt_rounded,
                            dense: true,
                            onTap: controller.resetAll,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    MonoText(
                      '$total promo',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    AppButton(
                      key: const Key('sort-button'),
                      label: controller.currentSort.label,
                      icon: Icons.swap_vert_rounded,
                      compact: true,
                      onPressed: () => _showSortSheet(context, controller),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (failure != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: _FailurePanel(
                failure: failure,
                onRetry: controller.retryCatalog,
              ),
            ),
          )
        else if (total == 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: EmptyStatePanel(
                key: const Key('empty-filter'),
                icon: Icons.search_off_rounded,
                title: 'Tidak ada promo yang cocok',
                message:
                    'Tidak ada promo ${controller.category.label.toLowerCase()} '
                    'yang cocok dengan pencarian atau filter saat ini. '
                    'Reset filter untuk melihat semua promo.',
                actions: <Widget>[
                  AppButton(
                    key: const Key('empty-reset-button'),
                    label: 'Reset Filter',
                    icon: Icons.restart_alt_rounded,
                    variant: AppButtonVariant.primary,
                    onPressed: controller.resetAll,
                  ),
                ],
              ),
            ),
          )
        else ...<Widget>[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final item = items[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PromoCard(key: ValueKey<String>('card-${item.id}'), item: item),
                );
              }, childCount: items.length),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: Column(
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      _PageButton(
                        key: const Key('page-prev'),
                        icon: Icons.chevron_left_rounded,
                        semanticLabel: 'Halaman sebelumnya',
                        enabled: page > 0,
                        onTap: () => _goToPage(controller, page - 1),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: MonoText(
                          '${page + 1} / $totalPages',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      _PageButton(
                        key: const Key('page-next'),
                        icon: Icons.chevron_right_rounded,
                        semanticLabel: 'Halaman berikutnya',
                        enabled: page < totalPages - 1,
                        onTap: () => _goToPage(controller, page + 1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${AppController.pageSize} promo per halaman',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildActiveChips(
    BuildContext context,
    AppController controller,
    FilterState filter,
  ) {
    final chips = <Widget>[];

    Widget chip({
      required Key key,
      required String label,
      required VoidCallback onDeleted,
    }) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: AppChip(
          key: key,
          label: label,
          dense: true,
          onDeleted: onDeleted,
        ),
      );
    }

    if (filter.hasSearch) {
      chips.add(
        chip(
          key: const Key('active-query'),
          label: 'Cari: ${filter.query.trim()}',
          onDeleted: () => controller.setQuery(''),
        ),
      );
    }
    if (filter.exact) {
      chips.add(
        chip(
          key: const Key('active-exact'),
          label: 'Persis',
          onDeleted: () => controller.setExact(false),
        ),
      );
    }
    for (final platform in FilterOptions.platforms) {
      if (!filter.platforms.contains(platform)) continue;
      chips.add(
        chip(
          key: Key('active-platform-$platform'),
          label: platform,
          onDeleted: () => controller.togglePlatform(platform),
        ),
      );
    }
    for (final type in filter.promoTypes.toList()..sort()) {
      chips.add(
        chip(
          key: Key('active-type-$type'),
          label: 'Jenis: $type',
          onDeleted: () => controller.applyFilterState(
            filter.copyWith(promoTypes: _without(filter.promoTypes, type)),
          ),
        ),
      );
    }
    for (final store in filter.stores.toList()..sort()) {
      chips.add(
        chip(
          key: Key('active-store-$store'),
          label: 'Toko: $store',
          onDeleted: () => controller.applyFilterState(
            filter.copyWith(stores: _without(filter.stores, store)),
          ),
        ),
      );
    }
    if (filter.minDiscountPercent > 0) {
      chips.add(
        chip(
          key: const Key('active-discount'),
          label: 'Diskon ≥ ${filter.minDiscountPercent}%',
          onDeleted: () =>
              controller.applyFilterState(filter.copyWith(minDiscountPercent: 0)),
        ),
      );
    }
    if (filter.minRatingPercent > 0) {
      chips.add(
        chip(
          key: const Key('active-rating'),
          label: 'Rating ≥ ${filter.minRatingPercent}%',
          onDeleted: () =>
              controller.applyFilterState(filter.copyWith(minRatingPercent: 0)),
        ),
      );
    }
    if (filter.minReviews > 0) {
      chips.add(
        chip(
          key: const Key('active-reviews'),
          label: 'Ulasan ≥ ${filter.minReviews}',
          onDeleted: () =>
              controller.applyFilterState(filter.copyWith(minReviews: 0)),
        ),
      );
    }
    if (filter.maxPriceIdr != null) {
      chips.add(
        chip(
          key: const Key('active-maxprice'),
          label: 'Harga ≤ ${Formatters.rupiah(filter.maxPriceIdr!)}',
          onDeleted: () =>
              controller.applyFilterState(filter.copyWith(maxPriceIdr: null)),
        ),
      );
    }
    if (controller.currentSort != controller.defaultSort) {
      chips.add(
        chip(
          key: const Key('active-sort'),
          label: 'Urut: ${controller.currentSort.label}',
          onDeleted: () => controller.setSort(controller.defaultSort),
        ),
      );
    }
    return chips;
  }

  Set<String> _without(Set<String> source, String value) {
    final next = Set<String>.of(source);
    next.remove(value);
    return next;
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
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
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? palette.onAction : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PageButton extends StatelessWidget {
  const _PageButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final foreground = enabled ? palette.textPrimary : palette.textSecondary;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(color: palette.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              icon,
              size: 22,
              color: enabled
                  ? foreground
                  : foreground.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    );
  }
}

class _FailurePanel extends StatelessWidget {
  const _FailurePanel({required this.failure, required this.onRetry});

  final CatalogFailure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final stale = failure.staleCacheAtUtc;
    final staleLine = stale == null
        ? null
        : 'Cache terakhir: ${Formatters.dateTimeWib(stale)}';
    final retry = onRetry;
    switch (failure.kind) {
      case CatalogFailureKind.rateLimited:
        final retryAfter = failure.retryAfter;
        final retryAt = failure.retryAtUtc;
        final buffer = StringBuffer();
        if (retryAfter != null && retryAt != null) {
          buffer
            ..writeln(
              'Perkiraan coba lagi: ${Formatters.timeWib(retryAt)} '
              '(±${Formatters.waitDuration(retryAfter)})',
            )
            ..write('Retry-After: ${retryAfter.inSeconds} dtk');
        } else {
          buffer.write(
            'Retry-After tidak tersedia; coba lagi beberapa saat lagi.',
          );
        }
        if (staleLine != null) buffer.write('\n$staleLine');
        return EmptyStatePanel(
          key: const Key('failure-rate-limit'),
          icon: Icons.hourglass_bottom_rounded,
          title: 'Terlalu banyak permintaan (429)',
          message: failure.message,
          detail: buffer.toString(),
          danger: true,
          actions: <Widget>[
            AppButton(
              key: const Key('retry-button'),
              label: 'Coba Lagi',
              icon: Icons.refresh_rounded,
              variant: AppButtonVariant.primary,
              onPressed: retry,
            ),
          ],
        );
      case CatalogFailureKind.offline:
      case CatalogFailureKind.timeout:
        final isTimeout = failure.kind == CatalogFailureKind.timeout;
        return EmptyStatePanel(
          key: Key(isTimeout ? 'failure-timeout' : 'failure-offline'),
          icon: isTimeout
              ? Icons.timer_off_outlined
              : Icons.wifi_off_rounded,
          title: isTimeout ? 'Koneksi waktu habis' : 'Kamu sedang offline',
          message: failure.message,
          detail: staleLine,
          actions: <Widget>[
            AppButton(
              key: const Key('retry-button'),
              label: 'Coba Lagi',
              icon: Icons.refresh_rounded,
              variant: AppButtonVariant.primary,
              onPressed: retry,
            ),
          ],
        );
    }
  }
}

class _SortSheet extends StatelessWidget {
  const _SortSheet({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final selected = controller.currentSort;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SheetHeader(
            title: 'Urutkan',
            subtitle: '12 pilihan urutan untuk tab ${controller.category.label}.',
          ),
          Flexible(
            fit: FlexFit.loose,
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 8),
              itemCount: SortOption.values.length,
              itemBuilder: (itemContext, index) {
                final option = SortOption.values[index];
                final active = option == selected;
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: Key('sort-option-${option.id}'),
                    onTap: () {
                      controller.setSort(option);
                      Navigator.of(context).pop();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: palette.border,
                            width: index == SortOption.values.length - 1
                                ? 0
                                : 1,
                          ),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              option.label,
                              style: TextStyle(
                                fontFamily: AppTheme.uiFont,
                                fontSize: 14,
                                fontWeight: active
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: active
                                    ? palette.textPrimary
                                    : palette.textSecondary,
                              ),
                            ),
                          ),
                          if (active)
                            Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: palette.textPrimary,
                            ),
                        ],
                      ),
                    ),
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

class _SavePresetDialog extends StatefulWidget {
  const _SavePresetDialog();

  @override
  State<_SavePresetDialog> createState() => _SavePresetDialogState();
}

class _SavePresetDialogState extends State<_SavePresetDialog> {
  final TextEditingController _nameController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Nama preset wajib diisi.');
      return;
    }
    Navigator.of(context).pop(name);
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
          'Simpan Filter',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          'Preset menyimpan filter, kategori, dan urutan tab yang sedang aktif.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: _error == null ? palette.border : palette.accentDanger,
              width: 1,
            ),
          ),
          alignment: Alignment.centerLeft,
          child: TextField(
            key: const Key('preset-name-field'),
            controller: _nameController,
            autofocus: true,
            maxLength: 40,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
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
              hintText: 'Contoh: RPG murah di Steam',
              hintStyle: TextStyle(
                fontFamily: AppTheme.uiFont,
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
                color: palette.textSecondary,
              ),
            ),
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            _error!,
            style: textTheme.bodySmall?.copyWith(color: palette.accentDanger),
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
              key: const Key('preset-save-confirm'),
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
