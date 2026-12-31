import 'package:material_ui/material_ui.dart';

import '../core/design/app_palette.dart';
import '../core/design/app_theme.dart';
import '../core/formatters.dart';
import '../models/catalog_item.dart';
import '../models/filter_preset.dart';
import '../models/filter_state.dart';
import '../models/store_platform.dart';
import '../services/api/api_support.dart';
import '../services/catalog_repository.dart';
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.read(context);
    if (_controller != controller) {
      _controller?.removeListener(_onControllerChanged);
      _controller = controller;
      controller.addListener(_onControllerChanged);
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

    return RefreshIndicator(
      key: const Key('catalog-refresh'),
      onRefresh: controller.refreshCatalog,
      color: palette.action,
      backgroundColor: palette.surface,
      child: CustomScrollView(
        key: const Key('catalog-scroll'),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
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
                      Expanded(
                        child: Text(
                          'TagZero',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                  // Baris chip tipe: Semua | Gratis | Diskon (bisa kombinasi).
                  SizedBox(
                    height: 36,
                    child: SingleChildScrollView(
                      key: const Key('promo-type-filter-list'),
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: AppChip(
                              key: const Key('type-chip-all'),
                              label: 'Semua',
                              selected: filter.selectedTypes.isEmpty,
                              onTap: controller.clearPromoTypes,
                            ),
                          ),
                          for (final type in PromoCategory.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: AppChip(
                                key: Key('type-chip-${type.id}'),
                                label: type.label,
                                selected: filter.selectedTypes.contains(type),
                                onTap: () => controller.togglePromoType(type),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    key: const Key('filter-row-separator'),
                    height: 1,
                    color: palette.border,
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
                        icon: Icons.save_outlined,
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
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: AppChip(
                                  key: const Key('platform-chip-all'),
                                  label: 'Semua',
                                  selected: filter.storePlatform == null,
                                  onTap: () =>
                                      controller.setStorePlatform(null),
                                ),
                              ),
                              for (final platform in BookmarkPlatform.values)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: AppChip(
                                    key: Key(
                                      'platform-chip-${platform.name}',
                                    ),
                                    label: platform.label,
                                    selected:
                                        filter.storePlatform == platform,
                                    onTap: () =>
                                        controller.setStorePlatform(platform),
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
                            ..._buildActiveChips(context, controller, filter),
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
                      if (controller.isSearchingNormalPrices ||
                          controller.isSearchingSalePrices) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            controller.isSearchingSalePrices
                                ? 'Mencari harga diskon…'
                                : 'Mencari harga normal…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTheme.uiFont,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                      ] else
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
                  if (controller.normalPriceSearchError != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      controller.normalPriceSearchError!,
                      key: const Key('normal-search-error'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: palette.accentUrgent,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  _CatalogSyncStrip(controller: controller),

                ],
              ),
            ),
          ),
          if (failure == null && controller.isOffline)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _OfflineBanner(controller: controller),
              ),
            )
          else if (failure == null && _hasPartialIssues(controller))
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _SourceIssuePanel(controller: controller),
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
                      'Tidak ada promo yang cocok dengan pencarian atau filter '
                      'saat ini. Reset filter untuk melihat semua promo.',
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
                    child: PromoCard(
                      key: ValueKey<String>('card-${item.id}'),
                      item: item,
                    ),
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
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool _hasPartialIssues(AppController controller) {
    return controller.sourceStatuses.any(
      (status) =>
          !status.source.optional && status.state != SourceSyncState.updated,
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
    if (filter.selectedTypes.isNotEmpty) {
      final labels = filter.selectedTypes
          .map(
            (type) => type == PromoCategory.free ? 'Gratis' : 'Diskon',
          )
          .toList()
        ..sort();
      chips.add(
        chip(
          key: const Key('active-promo-types'),
          label: 'Tipe: ${labels.join(' + ')}',
          onDeleted: controller.clearPromoTypes,
        ),
      );
    }
    final storePlatform = filter.storePlatform;
    if (storePlatform != null) {
      chips.add(
        chip(
          key: const Key('active-store-platform'),
          label: 'Platform: ${storePlatform.label}',
          onDeleted: () => controller.setStorePlatform(null),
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
          onDeleted: () => controller.applyFilterState(
            filter.copyWith(minDiscountPercent: 0),
          ),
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
              color: enabled ? foreground : foreground.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogSyncStrip extends StatelessWidget {
  const _CatalogSyncStrip({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final rate = controller.usdIdrRate;
    final lastSync = controller.lastSyncUtc;
    final rateStatus = rate.isFallback
        ? 'estimasi'
        : rate.isStale
        ? 'tersimpan ${Formatters.dateWib(rate.updatedAtUtc)}'
        : Formatters.dateWib(rate.updatedAtUtc);
    return Container(
      key: const Key('catalog-sync-strip'),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.schedule_rounded,
                size: 15,
                color: palette.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  lastSync == null
                      ? 'Belum pernah sinkron'
                      : 'Sinkron ${Formatters.dateTimeWib(lastSync)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTheme.uiFont,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              AppButton(
                key: const Key('catalog-refresh-button'),
                label: controller.isRefreshing ? 'Memuat' : 'Perbarui',
                icon: Icons.refresh_rounded,
                compact: true,
                onPressed: controller.isRefreshing
                    ? null
                    : controller.refreshCatalog,
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: <Widget>[
              Icon(
                Icons.currency_exchange_rounded,
                size: 14,
                color: palette.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: MonoText(
                  'USD/IDR ${Formatters.rupiah(rate.rate.round())}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  rateStatus,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTheme.uiFont,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final usingSeed = controller.usingAnySeed;
    final lastSync = controller.lastSyncUtc;
    final title = usingSeed
        ? 'Mode offline · menampilkan katalog cadangan'
        : 'Mode offline · menampilkan data tersimpan';
    final detail = usingSeed
        ? 'Data live belum tersedia. Katalog cadangan tetap bisa dijelajahi.'
        : lastSync == null
        ? 'Data tersimpan tetap bisa dijelajahi.'
        : 'Data terakhir: ${Formatters.dateTimeWib(lastSync)}.';
    return FlatCard(
      key: const Key('offline-banner'),
      padding: const EdgeInsets.all(12),
      borderColor: palette.accentUrgent.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                Icons.wifi_off_rounded,
                size: 17,
                color: palette.accentUrgent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      style: textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          AppButton(
            key: const Key('sync-retry-button'),
            label: 'Coba lagi',
            icon: Icons.refresh_rounded,
            compact: true,
            onPressed: controller.isRefreshing
                ? null
                : controller.refreshCatalog,
          ),
        ],
      ),
    );
  }
}

class _SourceIssuePanel extends StatelessWidget {
  const _SourceIssuePanel({required this.controller});

  final AppController controller;

  String _message(SourceSyncStatus status) {
    final label = status.source.label;
    final usesSeed = status.source.category == PromoCategory.free
        ? controller.usingSeedFree
        : controller.usingSeedSale;
    final fallback = usesSeed
        ? 'katalog cadangan ditampilkan'
        : 'data tersimpan tetap ditampilkan';
    final error = status.error;
    switch (error?.kind) {
      case ApiFailureKind.rateLimited:
        final retry = error?.retryAfter;
        return retry == null
            ? '$label meminta jeda · coba lagi sebentar'
            : '$label meminta jeda · coba lagi dalam '
                  '${Formatters.waitDuration(retry)}';
      case ApiFailureKind.timeout:
        return '$label tidak merespons · $fallback';
      case ApiFailureKind.network:
      case ApiFailureKind.http:
      case ApiFailureKind.invalidResponse:
      case null:
        return '$label belum dapat diperbarui · $fallback';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final issues = controller.sourceStatuses
        .where(
          (status) =>
              !status.source.optional &&
              status.state != SourceSyncState.updated,
        )
        .toList(growable: false);
    if (issues.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('source-issue-panel'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Pembaruan sebagian',
            style: TextStyle(
              fontFamily: AppTheme.uiFont,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          for (var index = 0; index < issues.length; index++) ...<Widget>[
            if (index > 0) const SizedBox(height: 5),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _message(issues[index]),
                    style: TextStyle(
                      fontFamily: AppTheme.uiFont,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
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
          icon: isTimeout ? Icons.timer_off_outlined : Icons.wifi_off_rounded,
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
            subtitle: '12 pilihan urutan untuk katalog promo.',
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
