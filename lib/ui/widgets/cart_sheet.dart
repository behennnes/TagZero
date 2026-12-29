import 'package:material_ui/material_ui.dart';

import '../../core/design/app_palette.dart';
import '../../core/formatters.dart';
import '../../models/app_tab.dart';
import '../../state/app_scope.dart';
import 'common.dart';

Future<void> showCartSheet(BuildContext context) {
  return showAppBottomSheet<void>(
    context: context,
    builder: (_) => const _CartSheet(),
  );
}

class _CartSheet extends StatelessWidget {
  const _CartSheet();

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final palette = context.palette;
    final entries = controller.cart;
    final total = entries.fold<int>(
      0,
      (sum, entry) => sum + entry.effectivePriceIdr,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SheetHeader(
            title: 'Keranjang (${entries.length})',
            subtitle: 'Promo yang ingin diklaim nanti. Klaim tetap dilakukan di toko resmi.',
          ),
          if (entries.isEmpty)
            const Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: EmptyStatePanel(
                  icon: Icons.shopping_cart_outlined,
                  title: 'Keranjang kosong',
                  message: 'Tambahkan promo dari kartu katalog untuk menyimpannya di sini.',
                ),
              ),
            )
          else ...<Widget>[
            Flexible(
              fit: FlexFit.loose,
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                itemCount: entries.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: palette.border),
                itemBuilder: (itemContext, index) {
                  final entry = entries[index];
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
                                style: Theme.of(itemContext)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${entry.store} · ${entry.platforms.join(', ')}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(itemContext)
                                    .textTheme
                                    .bodySmall,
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
                          label: 'Hapus ${entry.title} dari keranjang',
                          child: GestureDetector(
                            key: Key('cart-remove-${entry.itemId}'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () =>
                                controller.removeCartItem(entry.itemId),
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
                },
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const SectionLabel('Estimasi total'),
                        const SizedBox(height: 3),
                        MonoText(
                          Formatters.rupiah(total),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: AppButton(
                      label: 'Lihat di Akun',
                      icon: Icons.person_outline_rounded,
                      compact: true,
                      onPressed: () {
                        Navigator.of(context).pop();
                        controller.setTab(AppTab.account);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
