import 'package:material_ui/material_ui.dart';

import '../../core/design/app_palette.dart';
import '../../core/formatters.dart';
import '../../models/catalog_item.dart';
import '../../models/filter_state.dart';
import 'common.dart';

/// Buka bottom sheet filter lokal untuk [category].
///
/// Mengembalikan [FilterState] baru bila `Terapkan` ditekan, atau `null` bila
/// ditutup tanpa menerapkan.
Future<FilterState?> showFilterSheet(
  BuildContext context, {
  required PromoCategory category,
  required FilterState initial,
}) {
  return showAppBottomSheet<FilterState>(
    context: context,
    builder: (_) => _FilterSheetBody(category: category, initial: initial),
  );
}

class _FilterSheetBody extends StatefulWidget {
  const _FilterSheetBody({required this.category, required this.initial});

  final PromoCategory category;
  final FilterState initial;

  @override
  State<_FilterSheetBody> createState() => _FilterSheetBodyState();
}

class _FilterSheetBodyState extends State<_FilterSheetBody> {
  late FilterState _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
  }

  void _update(FilterState next) => setState(() => _draft = next);

  void _toggleSet(String field, String value) {
    switch (field) {
      case 'types':
        final next = Set<String>.of(_draft.promoTypes);
        if (!next.remove(value)) next.add(value);
        _update(_draft.copyWith(promoTypes: next));
      case 'stores':
        final next = Set<String>.of(_draft.stores);
        if (!next.remove(value)) next.add(value);
        _update(_draft.copyWith(stores: next));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final category = widget.category;
    final isSale = category == PromoCategory.sale;
    final count = _draft.sheetActiveCount(category);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.86,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SheetHeader(
            title: 'Filter ${category.label}',
            subtitle:
                'Filter lokal untuk tab ${category.label}. Tekan Terapkan untuk menyimpan perubahan.',
          ),
          Flexible(
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (isSale) ...<Widget>[
                    _FilterSection(
                      title: 'Diskon minimal',
                      children: <Widget>[
                        for (final step in FilterOptions.discountSteps)
                          AppChip(
                            key: Key('sheet-discount-$step'),
                            label: '≥ $step%',
                            dense: true,
                            selected: _draft.minDiscountPercent == step,
                            onTap: () => _update(
                              _draft.copyWith(
                                minDiscountPercent:
                                    _draft.minDiscountPercent == step
                                    ? 0
                                    : step,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  _FilterSection(
                    title: 'Rating minimal',
                    children: <Widget>[
                      for (final step in FilterOptions.ratingSteps)
                        AppChip(
                          key: Key('sheet-rating-$step'),
                          label: '≥ $step%',
                          dense: true,
                          selected: _draft.minRatingPercent == step,
                          onTap: () => _update(
                            _draft.copyWith(
                              minRatingPercent:
                                  _draft.minRatingPercent == step ? 0 : step,
                            ),
                          ),
                        ),
                    ],
                  ),
                  _FilterSection(
                    title: 'Ulasan minimal',
                    children: <Widget>[
                      for (final step in FilterOptions.reviewSteps)
                        AppChip(
                          key: Key('sheet-reviews-$step'),
                          label: '≥ $step ulasan',
                          dense: true,
                          selected: _draft.minReviews == step,
                          onTap: () => _update(
                            _draft.copyWith(
                              minReviews: _draft.minReviews == step ? 0 : step,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (isSale)
                    _FilterSection(
                      title: 'Harga maksimal',
                      children: <Widget>[
                        AppChip(
                          key: const Key('sheet-maxprice-any'),
                          label: 'Tanpa batas',
                          dense: true,
                          selected: _draft.maxPriceIdr == null,
                          onTap: () =>
                              _update(_draft.copyWith(maxPriceIdr: null)),
                        ),
                        for (final step in FilterOptions.maxPriceSteps)
                          AppChip(
                            key: Key('sheet-maxprice-$step'),
                            label: '≤ ${Formatters.rupiah(step)}',
                            dense: true,
                            selected: _draft.maxPriceIdr == step,
                            onTap: () => _update(
                              _draft.copyWith(
                                maxPriceIdr: _draft.maxPriceIdr == step
                                    ? null
                                    : step,
                              ),
                            ),
                          ),
                      ],
                    ),
                  _FilterSection(
                    title: 'Jenis promo',
                    children: <Widget>[
                      for (final type in FilterOptions.promoTypes)
                        AppChip(
                          key: Key('sheet-type-$type'),
                          label: type,
                          dense: true,
                          selected: _draft.promoTypes.contains(type),
                          onTap: () => _toggleSet('types', type),
                        ),
                    ],
                  ),
                  _FilterSection(
                    title: category == PromoCategory.free
                        ? 'Toko sumber'
                        : 'Toko',
                    children: <Widget>[
                      for (final store in FilterOptions.storesFor(category))
                        AppChip(
                          key: Key('sheet-store-$store'),
                          label: store,
                          dense: true,
                          selected: _draft.stores.contains(store),
                          onTap: () => _toggleSet('stores', store),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Filter platform, pencarian, dan Persis diatur dari baris atas katalog.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: palette.border, width: 1),
              ),
            ),
            child: Row(
              children: <Widget>[
                AppButton(
                  key: const Key('filter-reset'),
                  label: 'Reset',
                  variant: AppButtonVariant.ghost,
                  onPressed: () => _update(_draft.resetSheetFields()),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    key: const Key('filter-apply'),
                    label: 'Terapkan ($count)',
                    variant: AppButtonVariant.primary,
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(_draft),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterSection extends StatelessWidget {
  const _FilterSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionLabel(title),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: children),
        ],
      ),
    );
  }
}
